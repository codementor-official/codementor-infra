-- 0060 — keep roadmap_enrollments.completed_courses / progress_percent honest when a roadmap's
-- course list changes, not only when a learner's lesson progress changes.
--
-- 0012 refreshes a learner's roadmap cache from lesson_progress. Adding a course to a published
-- roadmap, removing one or toggling is_optional (an approved revision rewrites roadmap_courses)
-- left every enrolment with the old numbers, e.g. "1/2 · 50%" on a roadmap that now has three
-- courses. Same rules as 0052 for courses: recount the counters only. status, completed_at and
-- last_activity_at are left alone, so a course-list edit never reopens a finished roadmap, never
-- revokes a certificate and never counts as learner activity.

BEGIN;

CREATE FUNCTION fn_recount_roadmap_progress(p_roadmap uuid)
RETURNS integer
LANGUAGE sql AS $$
  WITH total AS (
    SELECT count(*) FILTER (WHERE NOT rc.is_optional) AS n FROM roadmap_courses rc WHERE rc.roadmap_id = p_roadmap
  ), done AS (
    SELECT ce.user_id, count(*) AS n
    FROM roadmap_courses rc
    JOIN course_enrollments ce ON ce.course_id = rc.course_id AND ce.status = 'completed'
    WHERE rc.roadmap_id = p_roadmap AND NOT rc.is_optional
    GROUP BY ce.user_id
  ), fresh AS (
    SELECT re.user_id, COALESCE(d.n, 0)::int AS done,
           CASE WHEN t.n = 0 THEN 0 ELSE round(COALESCE(d.n, 0)::numeric * 100 / t.n, 2) END AS pct
    FROM roadmap_enrollments re CROSS JOIN total t LEFT JOIN done d ON d.user_id = re.user_id
    WHERE re.roadmap_id = p_roadmap
  ), changed AS (
    UPDATE roadmap_enrollments re
       SET completed_courses = f.done, progress_percent = f.pct
      FROM fresh f
     WHERE re.roadmap_id = p_roadmap AND re.user_id = f.user_id
       AND (re.completed_courses, re.progress_percent) IS DISTINCT FROM (f.done, f.pct)
    RETURNING 1
  )
  SELECT count(*)::int FROM changed;
$$;

CREATE FUNCTION fn_on_roadmap_course_list_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP <> 'DELETE' THEN
    PERFORM fn_recount_roadmap_progress(NEW.roadmap_id);
  END IF;
  IF TG_OP = 'DELETE' OR OLD.roadmap_id IS DISTINCT FROM NEW.roadmap_id THEN
    PERFORM fn_recount_roadmap_progress(OLD.roadmap_id);
  END IF;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_roadmap_courses_progress_recount
  AFTER INSERT OR DELETE OR UPDATE OF is_optional, course_id, roadmap_id ON roadmap_courses
  FOR EACH ROW EXECUTE FUNCTION fn_on_roadmap_course_list_change();

-- One-off backfill for enrolments that drifted before this trigger existed.
DO $$
DECLARE v_changed integer;
BEGIN
  SELECT COALESCE(sum(fn_recount_roadmap_progress(r.id)), 0) INTO v_changed FROM roadmaps r;
  RAISE NOTICE '0060: recounted % roadmap enrolment(s)', v_changed;
END $$;

COMMIT;
