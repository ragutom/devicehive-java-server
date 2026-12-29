# Database migration and controlled cutover

## Preflight (no production writes)
1. Inventory actual Docker images/digests, database major version, schema, roles, installed extensions, encoding, Flyway tables and migration checksums. Inventory public URLs and actual optional service use. Keep details private.
2. Identify effective JWT signing secret and its source (JWT_SECRET can override/store database jwt.secret); retain securely and do not leak it in any log or public artifact. Preserve secret for existing token compatibility; plan any rotation separately.
3. Make verified encrypted backup plus restore rehearsal with access control. Include required database roles/configuration and private service configuration. Restore to isolated staging, with no production connectivity. Use authorized sanitized data for shared tests.
4. Select supported PostgreSQL and driver/Flyway versions through compatibility checks; if database major upgrade required, plan supported dump/restore or pg_upgrade separately. Do not treat old dependency pin as support guarantee.

## Flyway
Check effective spring.flyway.table=schema_version and baselineOnMigrate=false in each service that migrates. Preserve prior checksums/history and avoid automatic baseline/repair unless an explicitly reviewed recovery plan calls for it. Fork plugin properties already contain those values. Run migration once in staging under controlled ownership before enabling multiple instances.
Additional upstream v4.0 migration V3_4_12__recreate_configuration_table_id_added.sql changes configuration PK from name to serial id. Inspect duplicate names before/after, verify all values and queries. If uniqueness is required, use a new reviewed migration rather than editing existing SQL.
Compare counts, key relationships, sequences, constraints, configuration values, permissions and application behavior. No real secret values in outputs. Cache data and live subscriptions may not survive PostgreSQL backup; document reconnect and volatile state plan.

## Cutover/rollback (later, separate approval)
- Back up and verify restore, stop/quiesce writes at planned maintenance window, migrate restored target; validate and switch ingress only after test/approval.
- Keep untouched old deployment/database snapshot and config available. Never start old 3.5 server against the migrated database without proven downgrade compatibility.
- Define acceptable data loss and reconciliation/restoration of writes made after cutover; simply switching old snapshot back loses newer writes. Rehearse rollback and entry/exit criteria.
- Verify device reconnection, existing JWTs, notifications, commands, error rates and resource footprint. Record owner-approved go/no-go and rollback triggers.

Status: source-based plan only; no database access or migration performed.
