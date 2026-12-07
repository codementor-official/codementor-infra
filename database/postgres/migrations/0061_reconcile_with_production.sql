-- 0061 — bring a database built only from this repo to the production schema.
--
-- Backend scripts (codementor-backend/scripts/migrate-*.mjs, seed-workspace-demo.mjs) and
-- `prisma db push` created these objects on production; no migration here ever did. A clean
-- database (CI, local integration specs) therefore missed columns the backend reads, e.g.
-- articles.cover_image_url. The DDL below is copied from `pg_dump -s` of production.
--
-- Every statement is guarded, so on production this file changes nothing.

BEGIN;

-- Ledger used by docker/scripts/migrate-postgres.sh (see database/docs/adr/0001).
CREATE TABLE IF NOT EXISTS infra_schema_migrations (
  filename   text PRIMARY KEY,
  applied_at timestamptz NOT NULL DEFAULT now()
);

-- scripts/migrate-client-support.mjs
ALTER TABLE articles ADD COLUMN IF NOT EXISTS cover_image_url text;

CREATE TABLE IF NOT EXISTS assignment_reminder_deliveries (
  assignment_id uuid        NOT NULL REFERENCES assignments(id) ON DELETE CASCADE,
  kind          varchar(20) NOT NULL,
  sent_at       timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ck_assignment_reminder_kind CHECK (kind IN ('due_soon', 'overdue')),
  CONSTRAINT pk_assignment_reminder_deliveries PRIMARY KEY (assignment_id, kind)
);
CREATE INDEX IF NOT EXISTS idx_assignment_reminder_deliveries_sent
  ON assignment_reminder_deliveries (sent_at DESC);

-- scripts/migrate-exercise-solutions.mjs
CREATE TABLE IF NOT EXISTS exercise_solutions (
  id          uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
  exercise_id uuid         NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
  author_id   uuid         NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title       varchar(160) NOT NULL,
  explanation text         NOT NULL,
  language    varchar(40),
  code        text,
  created_at  timestamptz  NOT NULL DEFAULT now(),
  updated_at  timestamptz  NOT NULL DEFAULT now(),
  deleted_at  timestamptz,
  CONSTRAINT exercise_solutions_title_length CHECK (char_length(trim(title)) BETWEEN 3 AND 160),
  CONSTRAINT exercise_solutions_explanation_length CHECK (char_length(trim(explanation)) BETWEEN 10 AND 20000),
  CONSTRAINT exercise_solutions_code_length CHECK (code IS NULL OR char_length(code) <= 30000)
);
CREATE INDEX IF NOT EXISTS exercise_solutions_exercise_created
  ON exercise_solutions (exercise_id, created_at DESC) WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS exercise_solution_comments (
  id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  solution_id uuid        NOT NULL REFERENCES exercise_solutions(id) ON DELETE CASCADE,
  author_id   uuid        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  body        text        NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz,
  CONSTRAINT exercise_solution_comments_body_length CHECK (char_length(trim(body)) BETWEEN 1 AND 5000)
);
CREATE INDEX IF NOT EXISTS exercise_solution_comments_solution_created
  ON exercise_solution_comments (solution_id, created_at) WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS exercise_solution_votes (
  solution_id uuid        NOT NULL REFERENCES exercise_solutions(id) ON DELETE CASCADE,
  user_id     uuid        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at  timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (solution_id, user_id)
);

-- prisma db push (backend 78f89a9 "complete workspace management APIs") and
-- scripts/migrate-workspace-ui.mjs
DO $$ BEGIN
  CREATE TYPE workspace_privacy AS ENUM ('public', 'private');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE TYPE workspace_join_policy AS ENUM ('open', 'approval', 'invite_only');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

ALTER TABLE study_groups
  ADD COLUMN IF NOT EXISTS avatar_url     text,
  ADD COLUMN IF NOT EXISTS avatar_key     text,
  ADD COLUMN IF NOT EXISTS cover_url      text,
  ADD COLUMN IF NOT EXISTS cover_key      text,
  ADD COLUMN IF NOT EXISTS privacy        workspace_privacy     NOT NULL DEFAULT 'private',
  ADD COLUMN IF NOT EXISTS join_policy    workspace_join_policy NOT NULL DEFAULT 'invite_only',
  ADD COLUMN IF NOT EXISTS cover_position text NOT NULL DEFAULT 'center',
  ADD COLUMN IF NOT EXISTS cover_fit      text NOT NULL DEFAULT 'cover',
  ADD COLUMN IF NOT EXISTS cover_height   text NOT NULL DEFAULT 'medium';

-- prisma db push (backend ad43cde "persist group chat messages"), same DDL as
-- scripts/seed-workspace-demo.mjs
CREATE TABLE IF NOT EXISTS workspace_messages (
  id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id   uuid        NOT NULL REFERENCES study_groups(id) ON DELETE CASCADE,
  sender_id  uuid        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  content    text        NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz
);
CREATE INDEX IF NOT EXISTS idx_workspace_messages_history
  ON workspace_messages (group_id, created_at DESC, id DESC);

CREATE TABLE IF NOT EXISTS workspace_message_reads (
  group_member_id uuid        PRIMARY KEY REFERENCES group_members(id) ON DELETE CASCADE,
  last_read_at    timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

-- Production created workspace_join_requests before 0026, with its own name for the unique key.
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_constraint
              WHERE conrelid = 'workspace_join_requests'::regclass
                AND conname = 'workspace_join_requests_group_id_user_id_key')
     AND NOT EXISTS (SELECT 1 FROM pg_constraint
              WHERE conrelid = 'workspace_join_requests'::regclass
                AND conname = 'workspace_join_requests_group_user_key') THEN
    ALTER TABLE workspace_join_requests
      RENAME CONSTRAINT workspace_join_requests_group_id_user_id_key TO workspace_join_requests_group_user_key;
  END IF;
END $$;

COMMIT;
