-- A published exercise that its author resubmits stays public while the revision waits for an
-- admin, the same way courses, roadmaps and articles do since 0055. The row keeps
-- status = 'published' (so every learner-facing query, in every service, still finds it and
-- lessons in live courses keep working) and review_requested_at marks the pending review.
-- exercise-service reads such a row as 'pending_review' in the studio and the moderation queue.
BEGIN;

ALTER TABLE exercises ADD COLUMN IF NOT EXISTS review_requested_at timestamptz;

ALTER TABLE exercises DROP CONSTRAINT IF EXISTS exercises_review_requested_published;
ALTER TABLE exercises ADD CONSTRAINT exercises_review_requested_published
  CHECK (review_requested_at IS NULL OR status = 'published');

COMMENT ON COLUMN exercises.review_requested_at IS
  'Set while a published exercise waits for re-review; the exercise stays public. Read as pending_review by exercise-service.';

COMMIT;
