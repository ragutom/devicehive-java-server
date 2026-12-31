# Roadmap and development backlog

DH-01 is the first task. Task IDs are stable project identifiers, not GitHub issue numbers. GitHub Issues is enabled; each task links to its corresponding issue. Use issues for discussion and evidence, and avoid duplicating tasks.
 
## Task backlog / acceptance criteria

### DH-01 — Baseline build: reproduce the fork on Java 17

GitHub: [#1](https://github.com/ragutom/devicehive-java-server/issues/1).

Status: baseline package built. Maven test discovery needs review. See the [DH-01 evidence](docs/DEVELOPMENT_LOG.md#2026-12-29--dh-01-baseline-build).

First task. Read AGENTS.md and the project docs. Confirm Git branch, JDK 17 and Maven >=3.8.3; build unchanged source and run available tests. Record actual artifact names, commands, build failures and test results. Resolve blockers only in minimal separately reviewed changes. Acceptance: reproducible documented build or a precise blocker report; source untouched unless approved.

### DH-02 — Make device-facing WebSocket Ping interval configurable

GitHub: [#2](https://github.com/ragutom/devicehive-java-server/issues/2).

Status: integrated into `native-modernization` and verified on loopback. Staging verification with representative hardware and the reverse proxy is pending.

Depends on baseline build. Configure the Java frontend's RFC 6455 control Ping schedule through `dh.websocket.ping.cron`. The owner selected a 30-second default and `0` to disable scheduled Pings. Preserve Ping/Pong frames and session behavior. Test the default, custom cron, disabled schedule, and invalid configuration. Capture frames from a representative idle device and check reverse proxy timeouts. Acceptance requires tests and capture that demonstrate configuration without a rebuild and preservation of the public API.

### DH-03 — Automate prerequisites and establish native Linux baseline with default profiles

GitHub: [#3](https://github.com/ragutom/devicehive-java-server/issues/3).

Status: in progress. The installer completed on an Ubuntu WSL staging instance and passed a repeat run, HTTPS login, authenticated device listing, and WSS upgrade. The clean Ubuntu Server VM rehearsal and command/notification round trips are pending. [Native baseline guide](deploy/native/README.md)

Depends on baseline build; prerequisite design can begin in parallel. Deliver repeatable, idempotent native Linux prerequisite installation, configuration templates, preflight and functional readiness checks on Ubuntu Server 24.04 LTS (owner-approved; initial amd64 test platform proposed). Derive exact configuration and compatible versions from checked-out source and tested dependencies, not stale installation docs. Automate JDK, PostgreSQL, Redis, Kafka/ZooKeeper and internal proxy setup, distinguish Maven build-time dependency, keep ports private and secrets external; no destructive database changes. Verify default profiles, service ordering and restart, synthetic device smoke tests, clean installation and safe repeated execution. See issue #3 for detailed acceptance criteria. DH-11 remains final production packaging.

### DH-04 — Benchmark resources and tune JVM/service sizing

GitHub: [#4](https://github.com/ragutom/devicehive-java-server/issues/4).

Status: planned.

Depends on native baseline. Compare Docker baseline and native workload at matched client counts, message rates, runtime and hardware. Measure total guest and per-process RAM/CPU, latency, reconnects, GC, disk, transport traffic. Tune heap, executors and broker/cache settings one at a time; record rollback. Acceptance: repeatable benchmark and demonstrated improvement without regressions; no assumed savings.

### DH-05 — Inventory and remove unused optional services

GitHub: [#5](https://github.com/ragutom/devicehive-java-server/issues/5).

Status: planned.

Depends on native baseline. Determine use of plugin, external WS proxy, MQTT, Redis replica, monitoring and other deployment-specific components. Test each exclusion independently. Acceptance: minimal validated topology and documented dependencies, no loss of existing device or API functionality.

### DH-06 — Validate direct Kafka Spring profiles and eliminate Node proxy if safe

GitHub: [#6](https://github.com/ragutom/devicehive-java-server/issues/6).

Status: planned.

Depends on native baseline and optional service inventory. Verify backend rpc-server, frontend/auth rpc-client, bean selection and legacy Kafka topic setup. Test authentication, command/notification delivery, concurrent responses, subscriptions, reconnection and restart. Acceptance: direct mode passes parity and resource tests before the proxy can be removed; retain default profile as rollback.

### DH-07 — Modernize Kafka admin/client and evaluate KRaft

GitHub: [#7](https://github.com/ragutom/devicehive-java-server/issues/7).

Status: planned.

Depends on direct Kafka validation. Inspect KafkaRpcTopicService ZooKeeper APIs and all broker/client dependencies. Replace legacy admin dependencies, select supported Kafka and compatible clients, test topic lifecycle, transport semantics and upgrade paths. Acceptance: verified KRaft-only topology without ZooKeeper, or documented blocker. Do not conflate direct profiles with KRaft compatibility.

### DH-08 — Audit and modernize dependencies incrementally

GitHub: [#8](https://github.com/ragutom/devicehive-java-server/issues/8).

Status: planned.

Start inventory after baseline build; security-sensitive work may run ahead of other phases. Generate resolved Maven dependency trees and SBOM; scan direct/transitive Java and any retained Node dependencies. Prioritize unsupported and vulnerable components, especially Spring, Kafka, JDBC, JWT, logging, Redis codec and Swagger assets. Select supported versions with compatibility tests; plan Spring Boot/Jakarta migration separately if necessary. Acceptance: validated lock/version changes, scan reports, risk disposition; no production approval from version numbers alone.

### DH-09 — Harden publicly exposed service and internal trust boundaries

GitHub: [#9](https://github.com/ragutom/devicehive-java-server/issues/9).

Status: planned.

Before public deployment. Verify ingress TLS/WSS, authentication/authorization and diagnostic endpoint access, CORS/origins, timeouts, limits, forwarded headers, credentials and private listeners; audit logging/actuator and Redis serialization. Use authorized staging tests and redact findings that reveal real infrastructure. Acceptance: documented threat model, verified private ports and authorized API behavior, security scan and risk review.

### DH-10 — Rehearse PostgreSQL migration and JWT continuity

GitHub: [#10](https://github.com/ragutom/devicehive-java-server/issues/10).

Status: planned.

Depends on native baseline and selected version stack. Inventory deployed schema and Flyway history; restore sanitized copy, preserve effective signing key securely, test migration V3_4_12 and configuration name uniqueness, compare rows/constraints and API behavior. Rehearse rollback including post-cutover writes. Acceptance: repeatable backup/restore, migration and rollback evidence; no production DB changes.

### DH-11 — Package native Linux install/upgrade with systemd

GitHub: [#11](https://github.com/ragutom/devicehive-java-server/issues/11).

Status: planned.

Depends on validated topology and security/migration gates. Create idempotent installer, external config templates, units, non-root users, readiness, restart limits, upgrade/rollback and backup docs. Preserve existing URL paths. Acceptance: clean test VM installation and rehearsed upgrade/uninstall; no embedded credentials; pinned verified artifacts.

### DH-12 — Run complete device/API regression and release readiness

GitHub: [#12](https://github.com/ragutom/devicehive-java-server/issues/12).

Status: planned.

Before production cutover. Compare actual deployed 3.5-era API and selected native build with sanitized fixtures and representative firmware devices. Validate auth/JWT, command/notification delivery, subscriptions, reconnect, Ping/Pong, query ordering, data migration, resource and security gates, rollback. Acceptance: owner-approved test matrix and explicit go/no-go; production deployment requires separate approval.

## Release gates
- Baseline reproducible, actual tests/captures and benchmarks recorded.
- Supported/risk-reviewed dependency stack and public security review.
- Confirmed application compatibility and restored-database migration plus rollback.
- Owner approves production rollout. Do not merge experimental changes to master prematurely.

DH-08 inventory and DH-09 threat model can begin after baseline; security blockers must be resolved before exposing any test or production deployment. DH-07 is optional if KRaft is not yet practical; record a safe supported alternative and its resource cost.
