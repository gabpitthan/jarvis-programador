# DATABASE ENGINEERING

Load for schema, queries, persistence, migrations, transactions or data integrity.

Check:
- real DB/version;
- data volume;
- nullability/defaults;
- indexes/cardinality;
- uniqueness/FKs/cascades;
- query plans when relevant;
- locking/concurrency;
- transaction duration/isolation;
- migration duration;
- backwards compatibility;
- rollout order;
- rollback;
- backups for destructive actions.

Never edit an already-applied migration silently.
For production, prefer backward-compatible evolution and EXPAND → MIGRATE → CONTRACT when needed.

Check idempotency, duplicate events, race conditions and lost updates.

## Target database is fail-closed

A migration/seed/test that reaches the wrong database is a data-integrity incident. For every project:

- The project's own config file (e.g. `.env` of the project) is the only source of the target database. Variables inherited from the shell — `DATABASE_URL`, `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`, `PGDATABASE`, `PGSERVICE`, `PGSERVICEFILE`, `PGPASSFILE`, `PGSSLMODE`, `PGOPTIONS` — must never override it, because libpq and most drivers read them implicitly.
- Before migrating: if any of those variables is present in the inherited environment and differs from the project config, ABORT naming the variable (never print its value). Equal values may proceed with a warning. Override only with an explicit flag that is logged.
- Run migration/seed processes with those variables removed from the environment and the connection string passed explicitly.
- Verify target identity before applying: expected `current_database()`, host/port, and a project identity marker created by the first migration. A non-empty database without the marker, or with another project's marker, aborts.
- Non-loopback hosts or production mode require an explicit flag and the production approval gates; local services bind to `127.0.0.1`.
- Separate roles: a `migrator` role owns DDL; the runtime `app` role has only the DML it needs, is not owner, has no `BYPASSRLS`/superuser. The app never connects with the migrator credentials.
- Keep a permanent regression test: export `DATABASE_URL`/`PGDATABASE` pointing to another database, run migrate, expect non-zero exit and the other database untouched.
