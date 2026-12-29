# Development log

## 2026-12-29 — DH-03 native prerequisite validation

- Started `feature/native-prerequisites` in a separate worktree from `origin/native-modernization` at `5a1e8bdb24de6cb34ff01afc0d724b15fd3a504e`. Added the read-only preflight and APT plan, signed artifact staging, candidate configuration and systemd units, and infrastructure readiness probes. [DH-03 / issue #3](https://github.com/ragutom/devicehive-java-server/issues/3)
- Ubuntu 24.04.5 amd64 WSL reported systemd as PID 1. The final APT simulation resolved Java 17, PostgreSQL 16, Redis 7.0 and NGINX 1.24 with 22 new packages, two upgrades and zero removals on that host. Bash syntax checks and preflight regression tests passed. Kafka and Node signature verification, all three pinned artifact digests, and repeated download-stage validation passed. `systemd-analyze verify` accepted the candidate units with executable paths adjusted to the extracted test artifacts. [Native baseline guide](../deploy/native/README.md)
- The four DH-01 Boot JARs package PgJDBC 42.3.7. The proxy's untouched lockfile failed `npm ci` because KafkaJS was locked to 2.1.0 while the manifest required `^2.2.4`. The KafkaJS-only lockfile patch passed `npm ci --omit=dev --ignore-scripts`. An npm production dependency audit reported 11 findings, including 1 critical and 7 high.
- The temporary WSL fixture passed the Kafka 3.9.2 broker API and internal proxy topic-list checks on Temurin 17.0.21.1 and Node 22.24.0. Ports 2181, 9092 and 3000 were loopback-only. Starting the proxy before Kafka was ready proved unreliable. Stopping Kafka and ZooKeeper together left a stale broker registration on the next start. Waiting for broker readiness and stopping proxy, Kafka, then ZooKeeper produced a successful restart with the existing state. The fixture processes stopped after testing.
- Pending a clean, authorized Ubuntu Server VM for the privileged package and configuration steps, full repeat-install rehearsal, PostgreSQL/Redis authentication, NGINX TLS, Java startup, and synthetic authenticated API smoke tests. No packages were installed on the WSL host, and the application source and Flyway migrations were untouched.

## 2026-12-29 — planning foundation
- Recorded prior source audit and requirements in repository documentation, on native-modernization branch from fork master.
- Fork source baseline: upstream v4.0 SHA 8f30cf53c30372886e1893876698fbdd455ea4a6 plus four fork commits; POM 4.1.0, Java 17, Spring Boot 2.7.5.
- Existing fork modifications: 10-minute Java frontend Ping cron; plugin Flyway table/baseline configuration.
- Scope: documentation only. No Java/configuration changes, build, tests, runtime benchmarks, dependency scan, migration, or deployment performed.
- Initial GitHub issue creation returned HTTP 410: Issues disabled. Stable task IDs and issue-ready acceptance criteria are in ROADMAP.md; reconcile when Issues is enabled.
- Next: DH-01 baseline build in VS Code using Java 17/Maven >=3.8.3; do not start later work before reviewing the baseline.

## 2026-12-29 — GitHub issues enabled
- Created 12 GitHub issues for DH-01 through DH-12; [issue tracker](https://github.com/ragutom/devicehive-java-server/issues).
- Linked each actual issue number to ROADMAP.md; first task is [DH-01 / #1](https://github.com/ragutom/devicehive-java-server/issues/1). All tasks are unstarted.
- No source or runtime changes. Pull native-modernization before starting local work.

## 2026-12-29 — native deployment target
- Owner selected Ubuntu Server 24.04 LTS for DH-03. Initial amd64 VM validation is proposed; no architecture specified by owner.
- Issue #3, roadmap and development instructions now reflect prerequisite automation and selected OS. Exact dependency versions remain to be validated; no installer or runtime tests yet.

## Entry template
- Date / branch / issue / commit:
- Changes and decisions:
- Commands and actual results (redacted):
- Compatibility/security/benchmark evidence:
- Blockers or skipped tests:
- Next approved task:
