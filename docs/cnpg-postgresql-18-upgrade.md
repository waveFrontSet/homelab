# Upgrade CNPG from PostgreSQL 17 to 18

**Use a gradual blue/green migration in per-app waves:** install
`plugin-barman-cloud` in `cnpg-system` as a zero-impact prerequisite, stand up a
parallel `cnpg-pg18` cluster (PostgreSQL 18.7 **`standard-trixie`** + Barman
Cloud Plugin) alongside `cnpg-cluster` in the `cnpg-cluster` namespace, migrate
and soak applications **one database at a time** via short per-app offline
logical dumps/restores, start `blockydb` fresh on PG18, and retire PG17 only
after every app has soaked and a PG18 restore drill has passed. Leave PG17, its
PVCs, and its native `barmanObjectStore` Garage archive completely untouched
throughout. Do not combine this with app image upgrades or a CNPG operator
upgrade.

## 1. Findings, scope, and preflight checks

- **Target: PostgreSQL 18.7 (`standard-trixie` + Barman Cloud Plugin)** (the
  [current 18.x release](https://www.postgresql.org/support/versioning/) as
  checked on 2026-12-24; recheck before executing). Because `cnpg-pg18` uses
  `plugin-barman-cloud` (see
  [cnpg-barman-cloud-plugin-migration.md](cnpg-barman-cloud-plugin-migration.md)),
  Barman runs in a dedicated sidecar container instead of inside the PostgreSQL
  image—so we use the non-deprecated
  [standard/trixie catalog](https://github.com/cloudnative-pg/artifacts/blob/main/image-catalogs/catalog-standard-trixie.yaml)
  (which still bundles `pgvector`) instead of the deprecated `system-trixie`
  flavor. Pin an explicit tag **and** `@sha256:...` digest—currently
  `ghcr.io/cloudnative-pg/postgresql:18.7-202612210809-standard-trixie@sha256:098d55e73d851849dc7eb0cc4d7f2c93c33c57696bcccccedbde746641e21b54`.
  Verify architecture availability, extension versions (`vector`, `cube`,
  `earthdistance`, `pg_trgm`, `unaccent`, `uuid-ossp`), and plugin
  backup/restore against Garage with that exact digest in rehearsal.
- **Why logical migration instead of in-place `pg_upgrade`.** Live inspection
  confirmed CNPG **1.30.2** (chart `0.29.2`), three ready instances on
  `ghcr.io/cloudnative-pg/postgresql:17.5`, and Debian **bullseye** in the
  primary.
  [CNPG in-place `pg_upgrade`](https://github.com/cloudnative-pg/cloudnative-pg/blob/v1.30.2/docs/src/postgres_upgrades.md)
  requires the same OS distribution, while current
  [CNPG images](https://github.com/cloudnative-pg/postgres-containers#debian-releases)
  use Debian trixie/bookworm. Logical dump/restore bypasses both the OS mismatch
  and the 17.0–17.5 `pg_upgrade` replication-slot caveat.
- **Migration scope and sizing.** Only **5 databases** (~0.8 GiB total) are
  dumped and restored: `scrapydb`, `mealiedb`, `paperlessdb`, `immichdb`, and
  `authentikdb`. **`blockydb` (~3.4 GiB, 7-day retention in
  `apps/blocky/values.yaml`) starts fresh on PG18**—no dump or restore. Because
  all 6 databases are isolated (separate DB, role, and endpoint; Authentik SSO
  is strictly over HTTPS/OIDC), each app can cut over in its own short window.
- **PostgreSQL 18 compatibility focus.** Review the
  [18 migration notes](https://www.postgresql.org/docs/18/release-18.html#RELEASE-18-MIGRATION)
  and [18.7 notes](https://www.postgresql.org/docs/18/release-18-7.html).
  Preserve libc `C` collation/ctype and `UTF8` encoding, enable `dataChecksums`
  on PG18 (default on in 18; source is off), and let logical restore rebuild
  indexes naturally (no blanket `REINDEX`). Focus custom SQL checks on the two
  workloads we control—**`lcgo-offers` (`apps/scraper/job.yaml`)** and
  **Grafana's `dashboard-ah-lcg` queries**—plus **Mealie `v3.33.0`** (the one
  packaged app whose upstream example still cites PG17). Verify C extensions
  come from the PG18 image; never copy `.so` files from 17.
- **3-node hardware and backup capacity preflight.** The cluster has 3 nodes
  (`pneuma`, `ontos`, `logos` in `talos-config/terraform.tfvars`), and
  `longhorn-cnpg` uses `numberOfReplicas: "1"` with `dataLocality: strict-local`
  (`infrastructure/longhorn-extras/storageclass-cnpg.yaml`). Running both
  clusters adds **+30 GiB NVMe per node** plus 3 Postgres pods (each with a
  Barman sidecar container, `128–512 MiB` memory), 3 PgBouncer pods, and 1
  `plugin-barman-cloud` controller pod in `cnpg-system` (`64–256 MiB` memory).
  CNPG's `podAntiAffinityType: required` is cluster-scoped, so `cnpg-pg18` can
  co-locate 1 instance per node. Before starting, verify:
  - Per-node Longhorn NVMe free space comfortably holds +30 GiB + WAL (and
    temporary rehearsal volume).
  - Per-node RAM headroom—especially on `ontos`, which pins Home Assistant (up
    to 4 GiB).
  - Free space on Garage's shared **150 GiB** NFS PVC
    (`infrastructure/garage/helmrelease.yaml`) for dual Barman archives
    alongside `longhorn-backups`.

### Operator upgrade: defer chart `0.30.0` (CNPG `1.31.0`)

Live chart `0.29.2` (CNPG `1.30.2`) supports both PG17 and PG18. Keep it pinned
through this migration:

- [Chart `0.30.0`](https://github.com/cloudnative-pg/charts/releases/tag/cloudnative-pg-v0.30.0)
  /
  [CNPG `1.31.0`](https://github.com/cloudnative-pg/cloudnative-pg/blob/v1.31.0/docs/src/release_notes/v1.31.md)
  forces a
  [one-time rolling restart of every CNPG cluster](https://github.com/cloudnative-pg/cloudnative-pg/blob/v1.31.0/docs/src/installation_upgrade.md#upgrading-to-1310)
  (unsupervised switchover causes brief connection drops) and changes the
  default operand image for new clusters to **PG19**.
- Upgrade the operator in a separate commit **after** PG17 is retired and the
  PG18 restore drill has passed.
- [Native `barmanObjectStore` is supported in 1.31 and removed in 1.32](https://github.com/cloudnative-pg/cloudnative-pg/blob/v1.31.0/docs/src/appendixes/backup_barmanobjectstore.md).
  Because `cnpg-pg18` uses `plugin-barman-cloud` from day one, retiring PG17
  leaves zero clusters on native `barmanObjectStore` or `system-*` images, so
  future `1.31` → `1.32` operator upgrades need no further backup migration.

## 2. Prepare `plugin-barman-cloud`, `cnpg-pg18`, and rehearse

### 2.0 Install `plugin-barman-cloud` (isolated prerequisite PR)

Deploy `infrastructure/cnpg-barman-plugin/` (`plugin-barman-cloud` chart `0.9.0`
/ `v0.16.0` in `cnpg-system`, wired into
`clusters/trinity-processor/infrastructure.yaml` with
`dependsOn: [cnpg, cert-manager]` and `wait: true`, and added to `cnpg-extras`'s
`dependsOn`). See
[cnpg-barman-cloud-plugin-migration.md](cnpg-barman-cloud-plugin-migration.md)
for full details.

Verify before moving on:

```sh
kubectl get crd objectstores.barmancloud.cnpg.io
kubectl -n cnpg-system get certificate barman-cloud-server barman-cloud-client
kubectl -n cnpg-system get svc barman-cloud
kubectl -n cnpg-system rollout status deploy/plugin-barman-cloud
```

Confirm live PG17 `cnpg-cluster` pods did **not** restart and native PG17 WAL
archiving remains healthy.

### 2.1 Verify PG17 backups (standalone recovery drill)

1. Confirm healthy CNPG, Longhorn, and Garage. Live Barman archives to
   `s3://cnpg-backups/` at **`http://garage-release.garage:3900`** with implicit
   `serverName: cnpg-cluster`.
2. Verify a fresh PG17 base backup and recent archived WAL, then run an isolated
   restore following [cnpg-recovery.md](cnpg-recovery.md). Pin the **actual PG
   17.5 source image digest** in the temporary restore manifest so admission
   defaults cannot pick a different major version.
3. Once validated, **delete `cnpg-restore` immediately** so you aren't holding a
   third 30 GiB cluster on Longhorn during PG18 rehearsal. Keep the PG17 backup
   and WAL intact (note `retentionPolicy: "7d"` in
   `infrastructure/cnpg-extras/cluster.yaml` is not a guarantee beyond 7 days).

### 2.2 Rehearse PG18 dump/restore in a lightweight target

Create a temporary, non-Flux 1-instance PG18 rehearsal cluster
(`cnpg-pg18-rehearsal`, `instances: 1`, `storage.size: 10Gi`, pinned
`18.7-standard-trixie` digest, `localeCollate: C`, `localeCType: C`,
`encoding: UTF8`, `dataChecksums: true`, the same `spec.managed.roles` block
reusing the existing `*-db-secret` Secrets in `cnpg-cluster`, and a temporary
`ObjectStore/garage-cnpg-pg18-rehearsal` + `spec.plugins` for
`barman-cloud.cloudnative-pg.io`).

1. Verify server and extension readiness on `cnpg-pg18-rehearsal` (and if no
   `Pooler` is attached to `cnpg-pg18-rehearsal`, run
   `CREATE ROLE cnpg_pooler_pgbouncer;` so `pg_restore` can replay the
   `public.user_search` grants from pooled source DBs):
   ```sql
   SHOW server_version;
   SHOW data_checksums;
   SELECT name, default_version
   FROM pg_available_extensions
   WHERE name IN ('vector', 'cube', 'earthdistance', 'pg_trgm', 'unaccent', 'uuid-ossp')
   ORDER BY 1;
   ```
2. **Verify `plugin-barman-cloud` + Garage end-to-end:** confirm continuous WAL
   archiving into `s3://cnpg-backups/cnpg-pg18-rehearsal/` (check sidecar logs
   for any `boto3`/Garage checksum or path-style errors), run an on-demand
   `Backup` (`method: plugin`), and prove an isolated `Cluster` restore via
   `externalClusters[].plugin` from that backup + WAL before deleting the test
   restore cluster.
3. Check once that `app`, `postgres`, and `template1` on PG17 have no user
   objects, and confirm whether any large objects
   (`SELECT count(*) FROM pg_largeobject_metadata;`) or non-CNPG roles exist.
4. Rehearse the
   [single-database dump/restore procedure](#3-single-database-dump-and-restore-reused-per-wave)
   directly from the **live PG17 primary** (`pg_dump` uses a read-only MVCC
   snapshot and does not block normal writes) into `cnpg-pg18-rehearsal` for all
   5 migrated DBs (`scrapydb`, `mealiedb`, `paperlessdb`, `immichdb`,
   `authentikdb`).
5. **Specifically watch `immichdb` during `pg_restore --exit-on-error`:**
   `pg_dump` emits `SELECT pg_catalog.set_config('search_path', '', false);`,
   which can trigger `ERROR: type "earth" does not exist` (`earthdistance`/
   `cube`) or `f_unaccent` failures. Verify whether `--exit-on-error` succeeds
   cleanly; if it hits a `search_path` error, validate the
   [plain-stream fallback](#immichdb-search_path-fallback-if-rehearsal-hits-earthf_unaccent-errors)
   now so you never improvise during Wave 5.
6. Check restored extensions, schemas, indexes, row counts, and representative
   recent records, and time each DB's dump + restore. Never attach live writable
   media or run production webhooks against the rehearsal DB. Delete
   `cnpg-pg18-rehearsal` and `ObjectStore/garage-cnpg-pg18-rehearsal` once
   timings and checks pass.

### 2.3 Deploy production `cnpg-pg18` alongside `cnpg-cluster`

Add `ObjectStore/garage-cnpg-pg18`, `Cluster/cnpg-pg18`,
`Pooler/cnpg-pg18-pooler-rw`, and `ScheduledBackup/cnpg-pg18-weekly` in
`infrastructure/cnpg-extras/` and include them in
`infrastructure/cnpg-extras/kustomization.yaml` (full YAML templates in
[cnpg-barman-cloud-plugin-migration.md](cnpg-barman-cloud-plugin-migration.md#3-crd-and-manifest-changes-tailored-to-this-repo)).
Keep all existing `cnpg-cluster` resources untouched so Flux does not prune
PG17.

Key manifest details (note where `cnpg-pg18` **differs** from
`infrastructure/cnpg-extras/cluster.yaml`):

- **`spec.imageName` (required):** existing `cluster.yaml` omits `imageName`.
  Explicitly pin
  `ghcr.io/cloudnative-pg/postgresql:18.7-202612210809-standard-trixie@sha256:098d55e73d851849dc7eb0cc4d7f2c93c33c57696bcccccedbde746641e21b54`
  (or the latest digest tested in Step 2.2).
- **`spec.bootstrap.initdb` (explicit):** set `localeCollate: C`,
  `localeCType: C`, `encoding: UTF8`, and `dataChecksums: true`.
- **Reuse existing SOPS secrets (zero app password changes):** copy the exact
  `spec.managed.roles` block from `cluster.yaml` (all 6 roles with
  `inRoles: [pg_monitor, pg_signal_backend]`) referencing the existing
  `*-db-secret` Secrets in namespace `cnpg-cluster`. Keep
  `enableSuperuserAccess` omitted (`false`).
- **Barman Cloud Plugin instead of `spec.backup`:**
  - Create `ObjectStore/garage-cnpg-pg18` (`barmancloud.cnpg.io/v1`) in
    `cnpg-cluster` with top-level `retentionPolicy: "7d"`,
    `destinationPath: "s3://cnpg-backups/"`,
    `endpointURL: "http://garage-release.garage:3900"`,
    `s3AddressingStyle: path`, `s3Credentials` pointing at `cnpg-garage-secret`,
    `wal`/`data` `compression: gzip`, `wal.maxParallel: 4`, **no
    `configuration.serverName`**, and sidecar `env` setting
    `AWS_REQUEST_CHECKSUM_CALCULATION=when_required` and
    `AWS_RESPONSE_CHECKSUM_VALIDATION=when_required`.
  - On `Cluster/cnpg-pg18`, omit `spec.backup` completely and add `spec.plugins`
    with `name: barman-cloud.cloudnative-pg.io`, `isWALArchiver: true`, and
    `parameters: { barmanObjectName: garage-cnpg-pg18, serverName: cnpg-pg18 }`.
  - On `ScheduledBackup/cnpg-pg18-weekly` (and on-demand `Backup` CRs), set
    `method: plugin` and
    `pluginConfiguration: { name: barman-cloud.cloudnative-pg.io }`.
- **Storage, HA, and Pooler parity:** keep `instances: 3`,
  `storageClass: longhorn-cnpg`, `size: 30Gi`, and
  `podAntiAffinityType: required`. Mirror
  `infrastructure/cnpg-extras/pgbouncer.yaml` for `cnpg-pg18-pooler-rw`
  (`instances: 3`, `type: rw`, `poolMode: session`, `max_client_conn: "1000"`,
  `default_pool_size: "10"`).
- **Do NOT add the 5 migrated `Database` CRs yet:** adding a `Database` CR
  before its wave pre-creates an empty database and breaks
  `pg_restore --create`. Add each target `Database` CR
  (`metadata.name: <db>-pg18`, `spec.name: <db>`,
  `spec.cluster.name: cnpg-pg18`) **only after** that wave's restore finishes
  (the sole exception is `blockydb-pg18`, which starts fresh in Wave 3).

Wait for `cnpg-pg18` (3/3 Ready), `cnpg-pg18-pooler-rw` (3/3 Ready), and confirm
WAL archiving reaches `s3://cnpg-backups/cnpg-pg18/` and app credentials log in
cleanly via both `cnpg-pg18-rw` and `cnpg-pg18-pooler-rw`.

## 3. Single-database dump and restore (reused per wave)

Run PostgreSQL 18 `pg_dump`, `pg_restore`, and `psql` **inside the PG18
primary's `postgres` container**—no local PostgreSQL client tools and no
`kubectl port-forward` are required on your workstation. The `cnpg_migration_dump`
password is passed over `kubectl exec -i` stdin (never in command arguments,
`ps`, audit logs, or pod disk), while the custom-format `.dump` archive streams
to encrypted local workstation storage. For the restore, the local archive
streams back into `pg_restore` inside the PG18 primary over its local peer
socket (`/controller/run`). PgBouncer is bypassed, and remote superuser login
stays off.

For rehearsal, substitute `dst=cnpg-pg18-rehearsal`. For each production wave,
set `db=<wave-db>` **only after that wave's writer is frozen**.

### 3.1 Prepare the short-lived source role on PG17

Create a **short-lived** read-only dump role for the wave (never leave it active
across multi-day waves):

```bash
ns=cnpg-cluster
src=cnpg-cluster
src_pod=$(kubectl -n "$ns" get cluster "$src" -o jsonpath='{.status.currentPrimary}')
test -n "$src_pod" && kubectl -n "$ns" exec -it "$src_pod" -c postgres -- \
  psql -X -U postgres -d postgres
```

Replace `<UTC expiry>` with a near-term UTC timestamp (e.g., +2 hours), set a
random password via `\password` (not in SQL or shell history), then `\q`:

```sql
CREATE ROLE cnpg_migration_dump LOGIN BYPASSRLS VALID UNTIL '<UTC expiry>';
GRANT pg_read_all_data TO cnpg_migration_dump;
\password cnpg_migration_dump
\q
```

### 3.2 Dump the single frozen database (using PG18 tools in `$dst_pod`)

In a workstation shell (works in both `zsh` and `bash`) with `DUMP_ROOT` on an
encrypted filesystem:

```bash
set -euo pipefail
umask 077
# Force SPDY instead of WebSockets so large kubectl exec -i stdin streams
# (e.g. immichdb.dump) don't hit WebSocket ping i/o timeouts on kubectl >=1.30.
export KUBECTL_REMOTE_COMMAND_WEBSOCKETS=false
ns=cnpg-cluster
src=cnpg-cluster
dst=cnpg-pg18    # use cnpg-pg18-rehearsal for rehearsal
db=<target-db>   # e.g. scrapydb | mealiedb | paperlessdb | immichdb | authentikdb
DUMP_ROOT=/path/to/encrypted/staging
run=$(mktemp -d "$DUMP_ROOT/cnpg-pg18-${db}.XXXXXXXX")

dst_pod=$(kubectl -n "$ns" get cluster "$dst" -o jsonpath='{.status.currentPrimary}')
test -n "$dst_pod"

# Verify PG18 client tools inside $dst_pod
kubectl -n "$ns" exec "$dst_pod" -c postgres -- pg_dump --version
kubectl -n "$ns" exec "$dst_pod" -c postgres -- pg_restore --version

# Read the temporary password without echoing (not written to history or disk)
stty -echo; printf 'Password for cnpg_migration_dump: '; IFS= read -r DUMP_PW; stty echo; echo
```

Confirm PG17 primary state and dump atomically (if the primary changes mid-dump,
abort and restart from a clean directory):

```bash
test "$(printf '%s\n' "$DUMP_PW" | kubectl -n "$ns" exec -i "$dst_pod" -c postgres -- \
  sh -c 'IFS= read -r PGPASSWORD && export PGPASSWORD PGSSLMODE=require && exec psql -XAtw -h "$1" -U cnpg_migration_dump -d "$2" -c "SELECT current_setting('\''server_version_num'\'')::int / 10000 || '\'':'\'' || pg_is_in_recovery()::text"' \
  _ "${src}-rw.${ns}.svc" "$db")" = '17:false'

printf '%s\n' "$DUMP_PW" | kubectl -n "$ns" exec -i "$dst_pod" -c postgres -- \
  sh -c 'IFS= read -r PGPASSWORD && export PGPASSWORD PGSSLMODE=require && exec pg_dump -w --format=custom --quote-all-identifiers -h "$1" -U cnpg_migration_dump -d "$2"' \
  _ "${src}-rw.${ns}.svc" "$db" \
  > "$run/$db.dump.partial"

test -s "$run/$db.dump.partial"
test "$(head -c 5 "$run/$db.dump.partial")" = 'PGDMP'
mv "$run/$db.dump.partial" "$run/$db.dump"
```

*(Optional: for `PGSSLMODE=verify-full` instead of `require`, pipe the public
source CA cert into `/controller/tmp/source-ca.crt` on `$dst_pod` and add
`PGSSLROOTCERT=/controller/tmp/source-ca.crt`.)*

Clear `DUMP_PW` (`unset DUMP_PW`) and drop `cnpg_migration_dump` on PG17
(`REVOKE pg_read_all_data FROM cnpg_migration_dump; DROP ROLE cnpg_migration_dump;`).
Keep a restricted backup copy of `"$run/$db.dump"` without credentials.

### 3.3 Restore into `cnpg-pg18`

Verify `dst` is a PG18 primary, `cnpg_pooler_pgbouncer` exists (created
automatically by `Pooler/cnpg-pg18-pooler-rw` on production `cnpg-pg18`, or
manually in rehearsal), and `$db` does **not** exist yet (never use `--clean`
to paper over a pre-existing database):

```bash
test "$(kubectl -n "$ns" get cluster "$dst" -o jsonpath='{.status.currentPrimary}')" = "$dst_pod"
test "$(kubectl -n "$ns" exec "$dst_pod" -c postgres -- \
  psql -XAtw -h /controller/run -U postgres -d postgres -c \
  "SELECT current_setting('server_version_num')::int / 10000 || ':' || pg_is_in_recovery()::text")" = '18:false'
test "$(kubectl -n "$ns" exec "$dst_pod" -c postgres -- \
  psql -XAtw -h /controller/run -U postgres -d postgres -c \
  "SELECT rolname FROM pg_roles WHERE rolname = 'cnpg_pooler_pgbouncer'")" = 'cnpg_pooler_pgbouncer'
kubectl -n "$ns" exec "$dst_pod" -c postgres -- \
  psql -Xw -h /controller/run -U postgres -d postgres -c '\l'
```

Stream the archive into `pg_restore` and analyze the restored database (do not
pass `-t` to `kubectl exec`, the archive is binary):

```bash
test -s "$run/$db.dump"
test "$(kubectl -n "$ns" get cluster "$dst" -o jsonpath='{.status.currentPrimary}')" = "$dst_pod"

kubectl -n "$ns" exec -i "$dst_pod" -c postgres -- \
  sh -c 'pg_restore -w --exit-on-error --create -h /controller/run -U postgres -d postgres; rc=$?; cat >/dev/null; exit $rc' \
  < "$run/$db.dump"

kubectl -n "$ns" exec "$dst_pod" -c postgres -- \
  vacuumdb -w --analyze-in-stages -h /controller/run -U postgres -d "$db"
```

If restore fails partway through, stop, inspect the error, and `DROP DATABASE`
on `cnpg-pg18` before retrying—never rerun over a partial restore or modify
PG17.

#### `immichdb` `search_path` fallback (if rehearsal hits `earth`/`f_unaccent` errors)

If `pg_restore --exit-on-error` fails on `immichdb` because of the empty
`search_path`, convert the custom archive to a SQL stream and pipe to `psql`
entirely inside `$dst_pod`:

```bash
kubectl -n "$ns" exec -i "$dst_pod" -c postgres -- \
  bash -euo pipefail -c "pg_restore --create -f - \
    | sed \"s/SELECT pg_catalog.set_config('search_path', '', false);/SELECT pg_catalog.set_config('search_path', 'public, pg_catalog', true);/g\" \
    | psql -Xw -v ON_ERROR_STOP=1 -h /controller/run -U postgres -d postgres" \
  < "$run/immichdb.dump"
```

## 4. Gradual wave-by-wave cutover

### Standard per-wave loop

For each migrated wave (Waves 1, 2, 4, 5, 6):

1. **Freeze writers** for _that app only_ (see exact knobs below). Confirm zero
   active writer sessions to `$db` in PG17 `pg_stat_activity` and record a UTC
   cutoff timestamp.
2. **Dump & restore `$db`** using Section 3.
3. **Adopt the DB in Git:** add `<db>-pg18` (`spec.name: <db>`,
   `spec.cluster.name: cnpg-pg18`, plus any `spec.extensions` from
   `infrastructure/cnpg-extras/databases.yaml`) and confirm
   `kubectl -n cnpg-cluster get database <db>-pg18` reports `APPLIED: true`.
4. **Compare PG17 vs. PG18:** extensions, table/index counts, row counts on key
   tables, and recent records; verify the app's role can log in via its target
   service (`cnpg-pg18-rw` or `cnpg-pg18-pooler-rw`).
5. **Repoint and unfreeze** the app in Git, reconcile Flux, and confirm the
   running pod's actual env/config points at `cnpg-pg18*` (pay special attention
   to the ConfigMap/Secret restart traps in Waves 3 and 4).
6. **Validate** app reads/writes and confirm connections appear in PG18
   `pg_stat_activity` and **not** in PG17.
7. **Fence `$db` on PG17** so no stale pod or misconfiguration can ever cause
   split-brain writes back to PG17 (reversing this takes one command if you roll
   back):
   ```sql
   -- Run on cnpg-cluster (PG17) primary once the app is healthy on PG18:
   ALTER DATABASE <db> CONNECTION LIMIT 0;
   SELECT pg_terminate_backend(pid)
   FROM pg_stat_activity
   WHERE datname = '<db>' AND pid <> pg_backend_pid();
   ```
8. **Soak** and observe before starting the next wave.

**How to freeze an app cleanly with Flux:**

- **Git-managed freeze (safest):** set the replica count to `0` (or
  `spec.suspend: true` for Scraper) in Git, reconcile, dump/restore, then push
  one commit that both updates the DB host and restores replicas.
- **Fast CLI freeze (fewer commits):** run
  `flux suspend helmrelease <app> -n flux-system` and
  `kubectl -n <ns> scale deploy/<name> --replicas=0`, dump/restore, **commit and
  push the new DB host and run
  `flux reconcile kustomization apps -n flux-system --with-source` first**,
  verify ConfigMaps/Secrets updated in the app namespace, and **only then** run
  `flux resume helmrelease <app> -n flux-system`.

### Wave order and workload-specific details

| Wave  | Workload & DB                                         | Target service                         | Freeze knob & repo-specific gotchas                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      | Validation gate                                                                                                                                                                                                                                                                             |
| ----- | ----------------------------------------------------- | -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **1** | **Scraper + Grafana** (`scrapydb`)                    | `cnpg-pg18-rw.cnpg-cluster.svc`        | Check `kubectl -n scraper get jobs` (wait if running). CronJob `"0 3 * * 1"` has no `spec.timeZone`, so it runs **Monday 03:00 UTC**—avoid that window or set `spec.suspend: true` in `apps/scraper/job.yaml`. **No need to disable Grafana's read-only datasource** (just don't run DML in Explore). Preserve `vector` extension. Update `DB_HOST` in `apps/scraper/job.yaml` and `url` + **`postgresVersion: 1800`** (was `1600`) in `infrastructure/kube-prometheus/datasource-scrapydb.yaml`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        | Grafana `dashboard-ah-lcg` queries load cleanly; one manually triggered or scheduled scraper run succeeds (not both). **Trigger an immediate on-demand PG18 base `Backup` right after Wave 1** (don't wait for Sunday 03:00 `ScheduledBackup`—WAL is not restorable without a base backup). |
| **2** | **Mealie** (`mealiedb`)                               | `cnpg-pg18-pooler-rw.cnpg-cluster.svc` | `controllers.mealie.replicas: 0` in `apps/mealie/values.yaml` (`strategy: Recreate`). Update `POSTGRES_SERVER`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          | View/save a recipe, test `pg_trgm` fuzzy search, and test OIDC login (against PG17-backed Authentik).                                                                                                                                                                                       |
| **3** | **Blocky + Blocky UI** (`blockydb` — **fresh start**) | `cnpg-pg18-pooler-rw.cnpg-cluster.svc` | **No dump/restore.** (1) Add `blockydb-pg18` `Database` CR **first** and confirm `APPLIED: true`. (2) Update `queryLog.target` in `apps/blocky/values.yaml` (live `v0.39.0`) and SOPS `QUERY_LOG_TARGET` in `apps/blocky/blocky-ui-secret.sops.yaml`; reconcile Flux. (3) **Required restart:** `apps/blocky/values.yaml` mounts `config.yml` via **`subPath: config.yml`** (`bjw-s/app-template` adds no checksum annotation), so Kubernetes will **not** update running pods—run `kubectl -n blocky rollout restart deploy/blocky` and wait for `rollout status` (rolling update keeps DNS up across 3 replicas, and Blocky's GORM `AutoMigrate` creates `log_entries` on PG18). Verify `/app/config.yml` inside a running pod. (4) Only after Blocky writes new rows to PG18, run `kubectl -n blocky rollout restart deploy/blocky-ui` so it picks up the updated Secret. _(Emergency escape hatch if PG18 logging ever breaks Blocky: set `queryLog.type: none` + rollout restart `deploy/blocky`.)_ | DNS over UDP/TCP from a LAN client works continuously; fresh rows appear in PG18 `blockydb` and render in Blocky UI; zero connections to PG17.                                                                                                                                              |
| **4** | **Paperless-ngx** (`paperlessdb`)                     | `cnpg-pg18-pooler-rw.cnpg-cluster.svc` | Pause uploads, scan-to-consume, and mail ingestion; drain Celery tasks (Redis is a co-located sidecar without persistent queue storage); leave incoming files in `consume` NFS for later. Freeze with `controllers.webserver.replicas: 0` in `apps/paperless/values.yaml`. Update `PAPERLESS_DBHOST` in `apps/paperless/paperless.env`. **Critical check:** `apps/paperless/kustomization.yaml` generates ConfigMap `settings` with **`disableNameSuffixHash: true`** (`envFrom`), so editing `paperless.env` never auto-restarts Paperless. Explicitly verify `kubectl -n paperless get cm settings -o jsonpath='{.data.PAPERLESS_DBHOST}'` returns `cnpg-pg18-pooler-rw.cnpg-cluster.svc` **before** scaling back to `1`.                                                                                                                                                                                                                                                                              | Open/search existing documents, confirm System Status DB is OK, and ingest a test document.                                                                                                                                                                                                 |
| **5** | **Immich** (`immichdb`)                               | `cnpg-pg18-pooler-rw.cnpg-cluster.svc` | Live `v4.0.0` [supports PG14–19](https://github.com/immich-app/immich/blob/v4.0.0/docs/docs/administration/postgres-standalone.md) and auto-detects `pgvector` (`>=0.7 <2`, `DB_VECTOR_EXTENSION` unset). Back up library PVC and NFS media separately. Pause uploads and drain jobs (Redis is `emptyDir`). Freeze via `controllers.server.replicas: 0` in `apps/immich/values.yaml` (also stops Redis & ML sidecars). Restore `immichdb` (using the `search_path` fallback if rehearsal needed it), adopt `immichdb-pg18` CR with `extensions: [vector, cube, earthdistance]`, and confirm `pg_trgm`, `unaccent`, `uuid-ossp` are intact. Update `DB_HOSTNAME`.                                                                                                                                                                                                                                                                                                                                         | Open existing photos/videos, upload a test asset, run background jobs, and verify smart search + face recognition.                                                                                                                                                                          |
| **6** | **Authentik** (`authentikdb` — final wave)            | `cnpg-pg18-rw.cnpg-cluster.svc`        | [Upstream supports PG18](https://docs.goauthentik.io/install-config/configuration/#postgresql-settings). Warn about brief OIDC outage. Confirm `kubectl`/Flux works without Authentik, and note that Grafana sets `oauth_auto_login: true` (`infrastructure/kube-prometheus/values.yaml`)—use **`/login?disableAutoLogin`** with the `grafana-admin` Secret if you need Grafana during the outage. Freeze via `server.replicas: 0` and `worker.replicas: 0` in `apps/authentik/values.yaml`. Update `authentik.postgresql.host`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | Start server and worker; verify OIDC logins (Grafana, Paperless, Mealie, Immich, Home Assistant, Jellyfin) and healthy worker tasks.                                                                                                                                                        |

### Per-wave rollback

Because waves are isolated, a failure in one wave only affects that app:

- **Before PG18 accepts production writes for that app:** stop the app, revert
  its endpoint commit in Git (and confirm ConfigMap/Secret reconciled for
  Paperless/Blocky), remove the PG17 fence if applied
  (`ALTER DATABASE <db> CONNECTION LIMIT -1;`), and start the app back on PG17.
  Leave the failed PG18 database/dump for inspection.
- **After PG18 accepts production writes for that app:** freeze the app and
  prefer fixing forward or recovering PG18. Falling back to PG17 discards
  post-cutover writes (and any out-of-band media/document changes in Immich or
  Paperless) unless reconciled explicitly; do not assume a PG18 dump restores
  cleanly onto PG17. Keep the two clusters fenced against concurrent writes.

## 5. Final validation, restore drill, and PG17 retirement

1. **Take a fresh PG18 base backup after Wave 6** (create an on-demand
   `kind: Backup` targeting `cnpg-pg18` with `method: plugin` and
   `pluginConfiguration.name: barman-cloud.cloudnative-pg.io`) and confirm
   subsequent WAL segments archive under `s3://cnpg-backups/cnpg-pg18/`.
2. **Prove PG18 recovery before retiring PG17:** run an isolated restore via
   `externalClusters[].plugin` (`barmanObjectName: garage-cnpg-pg18`,
   `serverName: cnpg-pg18`) from the new PG18 base backup + WAL (PITR cannot
   cross the 17→18 boundary). Verify all 6 databases, roles, and extensions in
   the restored cluster, then delete the test restore cluster.
3. **Verify zero PG17 traffic and clean GitOps state:**
   - Resume any suspended Flux HelmReleases/Kustomizations and confirm Git
     matches live state.
   - Check `pg_stat_activity` on `cnpg-cluster` (PG17) to confirm no application
     sessions remain.
   - Record cutover timestamps per wave, pinned PG18 image digest, backup IDs,
     and archive names. Update [cnpg-recovery.md](cnpg-recovery.md) to the
     plugin-based `cnpg-pg18` recovery format (from
     [cnpg-barman-cloud-plugin-migration.md](cnpg-barman-cloud-plugin-migration.md#34-recovery-manifest-changes-docscnpg-recoverymd))
     while keeping a note of the PG17 recovery parameters.
4. **Retire PG17 in two deliberate Git commits** after the agreed rollback
   window:
   - **Commit 1 (children first, while `cnpg-cluster` is still running):**
     remove `cnpg-cluster-weekly` (`ScheduledBackup`), `cnpg-pooler-rw`
     (`Pooler`), and the 6 old `Database` CRs targeting `cnpg-cluster`. Wait for
     Flux to prune them cleanly so CNPG clears their finalizers (databases stay
     intact inside PG17 because `databaseReclaimPolicy` defaults to `retain`).
   - **Commit 2 (old cluster):** remove `cnpg-cluster` (`cluster.yaml`).
     **Warning:** `longhorn-cnpg` sets `reclaimPolicy: Delete`, so deleting
     `cnpg-cluster` immediately deletes its 3×30 GiB Longhorn volumes.
   - **Do NOT delete the shared SOPS Secrets** (`*-db-secret.sops.yaml`,
     `cnpg-garage-secret.sops.yaml`, `cnpg-superuser-password.sops.yaml`) in
     `infrastructure/cnpg-extras/`—`cnpg-pg18` now depends on them.
5. **Housekeeping:** securely remove local `$DUMP_ROOT` staging directories once
   the rollback window closes, keep the old `cnpg-cluster` Garage archive per
   retention policy, and schedule the deferred CNPG chart `0.30.0` (1.31.0)
   upgrade separately (with PG17 retired, zero clusters remain on native
   `barmanObjectStore` or `system-*` images).
