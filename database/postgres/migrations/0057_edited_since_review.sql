-- Whether a published course, roadmap or article has saved changes that were not sent for
-- review again. The lecturer studio shows "Gửi duyệt lại" from it; before this the flag lived
-- only in the browser's localStorage and was lost on another device or after signing in again.
-- learning-service sets it on edits of published content and clears it on submit and on every
-- admin decision. Existing rows start false: nothing records which past edits were unsent.
BEGIN;

ALTER TABLE courses  ADD COLUMN IF NOT EXISTS edited_since_review boolean NOT NULL DEFAULT false;
ALTER TABLE roadmaps ADD COLUMN IF NOT EXISTS edited_since_review boolean NOT NULL DEFAULT false;
ALTER TABLE articles ADD COLUMN IF NOT EXISTS edited_since_review boolean NOT NULL DEFAULT false;

COMMIT;
