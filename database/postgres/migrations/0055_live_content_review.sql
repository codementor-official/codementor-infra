-- A published course, roadmap or article that its author resubmits stays public while the
-- revision waits for an admin. The row keeps status = 'published' (so every learner-facing
-- query still finds it) and review_requested_at marks the pending review. learning-service
-- reads such a row as 'pending_review' in the studio and the moderation queue.
BEGIN;

ALTER TABLE courses  ADD COLUMN IF NOT EXISTS review_requested_at timestamptz;
ALTER TABLE roadmaps ADD COLUMN IF NOT EXISTS review_requested_at timestamptz;
ALTER TABLE articles ADD COLUMN IF NOT EXISTS review_requested_at timestamptz;

ALTER TABLE courses  DROP CONSTRAINT IF EXISTS courses_review_requested_published;
ALTER TABLE courses  ADD CONSTRAINT courses_review_requested_published
  CHECK (review_requested_at IS NULL OR status = 'published');
ALTER TABLE roadmaps DROP CONSTRAINT IF EXISTS roadmaps_review_requested_published;
ALTER TABLE roadmaps ADD CONSTRAINT roadmaps_review_requested_published
  CHECK (review_requested_at IS NULL OR status = 'published');
ALTER TABLE articles DROP CONSTRAINT IF EXISTS articles_review_requested_published;
ALTER TABLE articles ADD CONSTRAINT articles_review_requested_published
  CHECK (review_requested_at IS NULL OR status = 'published');

COMMENT ON COLUMN courses.review_requested_at IS
  'Set while a published course waits for re-review; the course stays public. Read as pending_review by learning-service.';
COMMENT ON COLUMN roadmaps.review_requested_at IS
  'Set while a published roadmap waits for re-review; the roadmap stays public. Read as pending_review by learning-service.';
COMMENT ON COLUMN articles.review_requested_at IS
  'Set while a published article waits for re-review; the article stays public. Read as pending_review by learning-service.';

-- Withdrawing a submission used to leave the author's submit note in rejection_reason, and the
-- studio showed it as an admin's "returned" reason. A draft never carries a real one: create and
-- restore both clear it.
UPDATE courses   SET rejection_reason = NULL WHERE status = 'draft' AND rejection_reason IS NOT NULL;
UPDATE exercises SET rejection_reason = NULL WHERE status = 'draft' AND rejection_reason IS NOT NULL;

COMMIT;
