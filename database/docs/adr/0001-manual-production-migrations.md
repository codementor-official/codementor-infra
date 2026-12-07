# 0001. Apply production migrations by hand until the ledger is backfilled

- Status: accepted 2026-09-27, still in force
- Scope: `database/migrations`, `infra_schema_migrations` on production

## Context

On production, `infra_schema_migrations` records only 19 of the first 31 files. Migrations
0019–0021 and 0023–0029 were applied by backend scripts or by hand and never recorded.
`migrate-postgres.sh` trusts the ledger, so running it on production would replay those files.

A fresh database built only from this repo also lacks tables that older backend scripts created,
so a migration that drops or alters them must not assume they exist.

## Decision

- Do not run `migrate-postgres.sh` against production.
- Apply each new migration with
  `psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f <file>` (strip `?schema=` from the URL first), then
  `INSERT INTO infra_schema_migrations(filename) VALUES ('<file>')`.
- Rehearse first: on a freshly rebuilt local stack, then on production inside a transaction that
  ends in `ROLLBACK`.
- Migrations that touch legacy tables guard with `to_regclass(...)` / `IF EXISTS` (as 0030 does).

## Consequences

- Every production migration is a manual, two-step job. Forgetting the `INSERT` widens the drift.
- Backfilling the ledger for 0019–0021 and 0023–0029, after checking each file against the
  production schema, is the open task that makes `migrate-postgres.sh` safe again.
- `make database/reset` was already broken at the time (0026 and the seed need objects created by
  backend scripts). It needs its own fix.

## Update 2026-12-07: schema drift checked

A catalog diff (columns, constraints, indexes, enums, functions, triggers, views) between production
and a clean database built from 0001–0060 found two kinds of drift:

- Objects that backend scripts or `prisma db push` created on production only. 0061 adds them to
  the clean chain, guarded, so it is a no-op on production. After 0061 a clean database differs from
  production only in the next item.
- 0021 (drop the unused prerequisite graph) never ran on production. Production still has
  `chapter_/course_/exercise_/roadmap_course_prerequisites` (all empty, unused by the backend), six
  `fn_*_available/completed` functions, three `fn_reject_archived_*_edge` functions and their
  triggers. The fix is to apply 0021 on production with the usual backup and two-step procedure.

Production function bodies use CRLF line endings, which a clean database does not. This changes
nothing at runtime.

The ledger still lacks 0019–0021, 0023–0029 and 0032–0039, so `migrate-postgres.sh` is still unsafe on
production.
