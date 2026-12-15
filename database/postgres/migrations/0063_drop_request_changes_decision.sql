-- 0063 — moderation no longer has a "request changes" decision; admins only reject.
--
-- `rejected` already let the author edit and submit again, so `changes_requested` carried no
-- behaviour of its own. The backend stopped writing it; this moves any row still in that state to
-- `rejected`, keeping the reason the admin wrote (rejection_reason is untouched).
--
-- The enum values stay: removing a value from a PostgreSQL enum means rebuilding the type and every
-- column that uses it, for a value nothing writes any more.

BEGIN;

UPDATE courses   SET status = 'rejected' WHERE status = 'changes_requested';
UPDATE roadmaps  SET status = 'rejected' WHERE status = 'changes_requested';
UPDATE articles  SET status = 'rejected' WHERE status = 'changes_requested';
UPDATE exercises SET status = 'rejected' WHERE status = 'changes_requested';

COMMIT;
