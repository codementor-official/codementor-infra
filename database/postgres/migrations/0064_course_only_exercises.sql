-- 0064 — exercises that only the learners of a course can open.
--
-- Approving a course publishes its draft exercises. They all became `public`, so everyone could
-- solve the exercises of a paid course without buying it. The backend now publishes them as
-- `course` when the course has a price. Existing exercises keep their visibility.
--
-- Run this BEFORE deploying the backend that writes the new value. The old backend never reads or
-- writes it, so the order is safe. A new enum value cannot be used in the transaction that adds it;
-- nothing here does.

BEGIN;

ALTER TYPE exercise_visibility ADD VALUE IF NOT EXISTS 'course';

COMMENT ON COLUMN exercises.visibility IS
  'public = general catalogue; group = only in the group that published it (group_exercises); course = only for people who can open a course that uses it (course_access_grants), or in a preview lesson.';

COMMIT;
