-- Edits to published content are staged here instead of overwriting the live columns, so
-- learners keep seeing the approved version until an admin approves the change. Each column
-- holds the author's working copy:
--   roadmaps:  metadata, tags, estimated hours, course list (roadmap_courses untouched)
--   articles:  metadata + body HTML (Mongo article_contents untouched)
--   exercises: metadata, tags, limits + full content (Mongo exercise_contents untouched)
--   courses:   metadata, tags, chapter/lesson tree, per-lesson content (chapters, lessons,
--              lesson_progress and Mongo lesson_contents untouched; lessons removed in a
--              revision lose their progress only when the revision is approved)
-- The service folds it into the live columns / child rows / Mongo on approve. Only approval
-- folds it in: rejecting or archiving keeps it staged, because enrolled learners can still
-- open an archived course/roadmap. NULL = no unapproved edits.
BEGIN;

ALTER TABLE roadmaps  ADD COLUMN IF NOT EXISTS pending_revision jsonb;
ALTER TABLE articles  ADD COLUMN IF NOT EXISTS pending_revision jsonb;
ALTER TABLE exercises ADD COLUMN IF NOT EXISTS pending_revision jsonb;
ALTER TABLE courses   ADD COLUMN IF NOT EXISTS pending_revision jsonb;

COMMIT;
