-- Why an admin returned the pending revision of published content. A returned revision of
-- live content keeps the row 'published' (learners keep the approved version), so the reason
-- cannot live in rejection_reason: on a published row that column means "removal requested".
-- Set when an admin rejects or requests changes on a live revision; cleared on submit, on
-- approve, on archive and when the author discards the revision.
BEGIN;

ALTER TABLE courses   ADD COLUMN IF NOT EXISTS revision_feedback text;
ALTER TABLE roadmaps  ADD COLUMN IF NOT EXISTS revision_feedback text;
ALTER TABLE articles  ADD COLUMN IF NOT EXISTS revision_feedback text;
ALTER TABLE exercises ADD COLUMN IF NOT EXISTS revision_feedback text;

COMMIT;
