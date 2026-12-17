# Running pgrust with the operator

The operator drives PostgreSQL through standard binaries (`initdb`, `postgres`,
`pg_ctl`, `pg_controldata`, `pg_basebackup`, `pg_rewind`, `pg_isready`) and
plain SQL. pgrust is PostgreSQL 18 compatible on disk (`pg_control`, WAL,
base backups), on the wire (replication protocol) and in SQL, so almost nothing
in the operator had to change. The adaptation is an **image**, plus one SQL
query.

## Changes

### 1. Image (`contribute/pgrust/Dockerfile`)

`malisper/pgrust:v0.4-beta` ships pgrust's `postgres` and `initdb`, and the C
`psql`, `pg_basebackup`, `pg_isready`. It lacks what the instance manager calls
directly: `pg_ctl` (start/stop/status/reload/promote of temporary and recovery
servers), `pg_controldata` (system ID, WAL segment size, standby-sensitive
parameters), `pg_rewind` (re-attaching a former primary), `pg_resetwal`,
`pg_waldump`, `pg_archivecleanup`. The Dockerfile copies the stock
PostgreSQL 18 (bookworm, so glibc matches the image) builds of those into
`/opt/cnpg-pg/bin`, and also:

- installs `postgres-wrapper.sh` as `/opt/cnpg-pg/bin/postgres`. It answers
  `-V` with the version string stock `pg_ctl` insists on, and otherwise raises
  the stack limit (`ulimit -s 65520`), sets `RUST_MIN_STACK`, and execs pgrust
  with `-c io_method=sync -c max_stack_depth=60000` (the settings the pgrust
  README requires). Every code path that launches `postgres` — the main
  process and `pg_ctl` — goes through it;
- puts `/opt/cnpg-pg/bin` first in `PATH`; pgrust's own `initdb` is still the
  one found, so bootstrap uses pgrust's `initdb`;
- remaps the `postgres` user to uid/gid 26, which the operator uses;
- runs as uid 26 (the pgrust image defaults to root).

Build: `docker build -t pgrust-cnpg:18.6 contribute/pgrust`
(`--build-arg PGRUST_IMAGE=...` selects another pgrust image).

### 2. Operator config

No new settings. Set `POSTGRES_IMAGE_NAME` (operator environment, or
`make generate-manifest POSTGRES_IMAGE_NAME=...`) to make the pgrust image the
default for every `Cluster`, or set `spec.imageName` per cluster. The image tag
must start with the PostgreSQL major version (`18.6`) because the operator
parses it; for any other tag use an `ImageCatalog`.
Examples: `cluster-example.yaml`, `cluster-clone-example.yaml`.

### 3. Code: `pkg/management/postgres/probes.go`

`GetDecreasedSensibleSettings` ran only while a restart is pending. Its query
joined `pg_settings` with a `rank() OVER (...)` derived table over
`pg_file_settings`; pgrust's planner refuses it
(`gravity: refused ... Material over a child ... (D1108)`, SQLSTATE 0A000).
The instance status endpoint then returned HTTP 500 and the rolling update
stalled with *Instance Status Extraction Error*. The query now uses
`DISTINCT ON (name) ... ORDER BY name, seqno DESC`, which is equivalent and
accepted by both engines (verified to return the same row on PostgreSQL 18 and
pgrust). The unit test's query matcher was updated accordingly.

## Test results (minikube, arm64, operator built from this tree, pgrust v0.4-beta)

| Scenario | Result |
| --- | --- |
| 1 instance: initdb job with pgrust's `initdb`, ready, `app` login, DDL/DML | Pass |
| Scale to 3: `pg_basebackup` join, `streaming` replicas, slots `_cnpg_*` active, data replicated | Pass |
| Switchover (set `status.targetPrimary`) | Pass; old primary rejoined as replica |
| Failover (primary pod force-deleted) | Pass; replica promoted, no acknowledged data lost, old primary rejoined (`pg_rewind` ran, reported no rewind required) |
| Change `max_connections`/`work_mem` (rolling restart, including a decrease) | Pass after the query fix; **failed before it** |
| `bootstrap.pg_basebackup` clone from a running cluster | Pass |
| Metrics (`:9187`): `cnpg_collector_up 1`, DB sizes, replication slots | Pass |
| Engine only: `archive_command` archiving, `pg_stat_archiver`, `pg_basebackup`, `pg_backup_start/stop`, `pg_create_restore_point`, PITR with `restore_command` + `recovery_target_name` | Pass |

## Not verified / known limits

- **Operator-level backup and WAL archiving.** In-tree barman support is gone
  from the operator; `archive_command`/`restore_command` call the manager, which
  delegates to the barman-cloud plugin (cert-manager + object store). That was
  not installed here. The engine-level pieces it depends on (archiver, WAL
  format, backup API, PITR) pass, and the plugin never touches the database
  binaries, so it is expected to work, but that is an inference. Volume-snapshot
  backups were not tried (minikube has no snapshot CSI by default). A
  `Backup` resource's `pg_backup_start/stop` usage is covered by the engine test
  only.
- **`pg_rewind` with real divergence** was not exercised (the failover test
  produced "no rewind required"). Stock `pg_rewind` is present in the image.
- **Major upgrades**: there is no `pg_upgrade` in the image and pgrust has no
  other major version; in-place upgrade is unsupported.
- **Extensions and `shared_preload_libraries`** (e.g. `pg_stat_statements`,
  PostGIS, `spec.postgresql.extensions`) depend on what pgrust implements;
  not tested.
- **Other SQL the operator issues** (managed roles, `Database`/`Publication`/
  `Subscription` reconcilers, poolers, synchronous replication, replica
  clusters/distributed topology, logical import via `pg_dump`) was not
  exercised. Any other pgrust planner refusal like the one above will surface
  as a failed query in the instance manager log.
- pgrust is beta (production readiness is targeted for 2027); the instance runs
  as a non-root user here, unlike the image default.
- Image is built for the host architecture (arm64 here); the Dockerfile is
  multi-arch capable because both base images are, but only arm64 was run.
- Instance managers running before an operator upgrade that fixes the query
  cannot report status and block the in-place manager upgrade; recycle those
  pods once.
