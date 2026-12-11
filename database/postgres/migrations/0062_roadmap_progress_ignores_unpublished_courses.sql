-- 0062 — a course that leaves `published` after its roadmap went live stops counting against
-- learners who can no longer take it.
--
-- roadmap_courses keeps the row when a course is archived, sent back for changes or reverted to
-- the review queue, so fn_refresh_roadmap_progress (0012) and fn_recount_roadmap_progress (0060)
-- kept it in the total: a new learner could never finish the roadmap, because the course page is
-- a 404 for them. The learning-service API now hides such a course from anyone without access
-- (PrismaRoadmapRepository.listVisibleCourses); this migration makes the progress cache use the
-- same rule, per learner:
--
--   a course counts for a learner when it is published, OR the learner has a non-dropped
--   enrollment, OR an unrevoked access grant.
--
-- Learners who already study the course keep it in their total (and their completion), so taking a
-- course down never lowers anyone's percentage. Learners without access get a smaller total.
--
-- fn_recount_roadmap_progress still never reopens a finished roadmap. It now also marks an ACTIVE
-- enrollment completed when every course that still counts is done — otherwise a learner who had
-- finished everything except the course that was taken down would sit at 100% / "active" forever,
-- since nothing else calls fn_refresh_roadmap_progress once they stop studying.

BEGIN;

CREATE FUNCTION fn_course_visible_to(p_user uuid, p_course uuid)
RETURNS boolean
LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM courses c WHERE c.id = p_course AND c.status = 'published')
      OR EXISTS (SELECT 1 FROM course_enrollments ce
                  WHERE ce.course_id = p_course AND ce.user_id = p_user AND ce.status <> 'dropped')
      OR EXISTS (SELECT 1 FROM course_access_grants g
                  WHERE g.course_id = p_course AND g.user_id = p_user AND g.revoked_at IS NULL);
$$;

CREATE OR REPLACE FUNCTION fn_refresh_roadmap_progress(p_user uuid, p_roadmap uuid)
RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
  v_total   integer;
  v_done    integer;
  v_percent numeric(5,2);
BEGIN
  SELECT count(*)
    INTO v_total
  FROM roadmap_courses rc
  WHERE rc.roadmap_id = p_roadmap
    AND NOT rc.is_optional
    AND fn_course_visible_to(p_user, rc.course_id);

  SELECT count(*)
    INTO v_done
  FROM roadmap_courses rc
  JOIN course_enrollments ce ON ce.course_id = rc.course_id AND ce.user_id = p_user
  WHERE rc.roadmap_id = p_roadmap
    AND NOT rc.is_optional
    AND ce.status = 'completed';

  v_percent := CASE WHEN COALESCE(v_total, 0) = 0 THEN 0
                    ELSE round((LEAST(v_done, v_total)::numeric * 100) / v_total, 2) END;

  UPDATE roadmap_enrollments re
     SET completed_courses = v_done,
         progress_percent  = v_percent,
         last_activity_at  = now(),
         status       = CASE WHEN v_total > 0 AND v_done >= v_total THEN 'completed'::enrollment_status
                             WHEN re.status = 'completed' THEN 'active'::enrollment_status
                             ELSE re.status END,
         completed_at = CASE WHEN v_total > 0 AND v_done >= v_total THEN COALESCE(re.completed_at, now())
                             ELSE NULL END
   WHERE re.user_id = p_user AND re.roadmap_id = p_roadmap;
END;
$$;

CREATE OR REPLACE FUNCTION fn_recount_roadmap_progress(p_roadmap uuid)
RETURNS integer
LANGUAGE sql AS $$
  WITH fresh AS (
    SELECT re.user_id,
           (SELECT count(*) FROM roadmap_courses rc
             WHERE rc.roadmap_id = p_roadmap AND NOT rc.is_optional
               AND fn_course_visible_to(re.user_id, rc.course_id))::int AS total,
           (SELECT count(*) FROM roadmap_courses rc
              JOIN course_enrollments ce
                ON ce.course_id = rc.course_id AND ce.user_id = re.user_id AND ce.status = 'completed'
             WHERE rc.roadmap_id = p_roadmap AND NOT rc.is_optional)::int AS done
    FROM roadmap_enrollments re
    WHERE re.roadmap_id = p_roadmap
  ), scored AS (
    SELECT user_id, done, total,
           CASE WHEN total = 0 THEN 0 ELSE round(LEAST(done, total)::numeric * 100 / total, 2) END AS pct,
           (total > 0 AND done >= total) AS finished
    FROM fresh
  ), changed AS (
    UPDATE roadmap_enrollments re
       SET completed_courses = s.done,
           progress_percent  = s.pct,
           -- Only ACTIVE becomes completed; a completed roadmap is never reopened, a dropped one
           -- is left alone.
           status       = CASE WHEN s.finished AND re.status = 'active' THEN 'completed'::enrollment_status
                               ELSE re.status END,
           completed_at = CASE WHEN s.finished AND re.status = 'active' THEN now() ELSE re.completed_at END
      FROM scored s
     WHERE re.roadmap_id = p_roadmap AND re.user_id = s.user_id
       AND ((re.completed_courses, re.progress_percent) IS DISTINCT FROM (s.done, s.pct)
            OR (s.finished AND re.status = 'active'))
    RETURNING 1
  )
  SELECT count(*)::int FROM changed;
$$;

-- A course entering or leaving `published` changes the total of every learner without access.
CREATE FUNCTION fn_on_course_visibility_change() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE r record;
BEGIN
  FOR r IN SELECT DISTINCT rc.roadmap_id FROM roadmap_courses rc WHERE rc.course_id = NEW.id LOOP
    PERFORM fn_recount_roadmap_progress(r.roadmap_id);
  END LOOP;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_courses_roadmap_visibility
  AFTER UPDATE OF status ON courses
  FOR EACH ROW
  WHEN ((OLD.status = 'published') IS DISTINCT FROM (NEW.status = 'published'))
  EXECUTE FUNCTION fn_on_course_visibility_change();

-- One-off backfill: roadmaps that already contain a course which is no longer published.
DO $$
DECLARE
  r record;
  v_changed integer := 0;
BEGIN
  FOR r IN
    SELECT DISTINCT rc.roadmap_id
    FROM roadmap_courses rc JOIN courses c ON c.id = rc.course_id
    WHERE c.status <> 'published'
  LOOP
    v_changed := v_changed + fn_recount_roadmap_progress(r.roadmap_id);
  END LOOP;
  RAISE NOTICE '0062: recounted % roadmap enrolment(s)', v_changed;
END;
$$;

COMMIT;
