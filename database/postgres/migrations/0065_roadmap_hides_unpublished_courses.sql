-- 0065 — a course that leaves `published` disappears from its roadmaps for every learner.
--
-- 0062 kept such a course in the roadmap of learners who already had an enrollment or a grant, so
-- they still saw it and it still counted in their total. Product decision (2026-12-17): learners
-- never see it in a roadmap; they keep reaching the course itself from "Khóa học của tôi". The
-- roadmap owner and admins still see it, with its status (listCourses, unchanged).
--
-- The learning-service API applies the same rule (PrismaRoadmapRepository.listVisibleCourses,
-- PrismaEnrollmentRepository.findRoadmapProgress). Here:
--
--   * fn_course_visible_to counts a course only while it is published. p_user stays in the
--     signature so callers need no change.
--   * `done` counts only courses that still count, so a completed course that was taken down cannot
--     stand in for a published one the learner has not finished.
--
-- Totals can only shrink, so percentages can only rise. fn_recount_roadmap_progress still never
-- reopens a finished roadmap and still finishes an ACTIVE one when everything that counts is done.

BEGIN;

CREATE OR REPLACE FUNCTION fn_course_visible_to(p_user uuid, p_course uuid)
RETURNS boolean
LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM courses c WHERE c.id = p_course AND c.status = 'published');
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
    AND ce.status = 'completed'
    AND fn_course_visible_to(p_user, rc.course_id);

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
             WHERE rc.roadmap_id = p_roadmap AND NOT rc.is_optional
               AND fn_course_visible_to(re.user_id, rc.course_id))::int AS done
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

-- One-off backfill: roadmaps that contain a course which is no longer published.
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
  RAISE NOTICE '0065: recounted % roadmap enrolment(s)', v_changed;
END;
$$;

COMMIT;
