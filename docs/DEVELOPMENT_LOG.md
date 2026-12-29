# Development log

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
