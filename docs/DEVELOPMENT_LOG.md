# Development log

## 2026-12-29 — DH-02 configurable frontend WebSocket Ping

- Changes are local to `feature/websocket-ping-cron`, based on `native-modernization` at `5a1e8bdb24de6cb34ff01afc0d724b15fd3a504e`. The DH-01 documentation is under review in PR #13. [DH-02 / issue #2](https://github.com/ragutom/devicehive-java-server/issues/2)
- `SessionMonitor` resolves `dh.websocket.ping.cron` at frontend startup. The owner changed the default to `0/30 * * * * *` (every 30 seconds) and selected `0` to disable scheduled Pings. [Frontend configuration](COMPATIBILITY.md#frontend-websocket-ping-configuration)
- With Temurin 17.0.7 and Maven 3.9.11, `mvn -o clean package` succeeded in all 14 reactor projects after the owner's update. Surefire ran six frontend tests with zero failures, errors, or skips. The tests cover the 30-second default, custom cron, `DH_WEBSOCKET_PING_CRON=0`, invalid startup configuration, and control Ping delivery to open sessions. The existing JUnit 4 suites remained undiscovered.
- The loopback test used the frontend WebSocket handler on embedded Undertow with a synthetic principal and mocked service dependencies. With `0/2 * * * * *`, the idle JDK client observed two control Pings, and the frontend handler observed two Pongs. The test verified the WebSocket close handshake before shutdown.
- Representative hardware, a disposable staging deployment, and the effective reverse proxy timeout were unavailable for this run. The checkout contains no NGINX timeout settings to verify. Staging acceptance requires a sanitized idle-device capture through the proxy with the default and custom schedules and with scheduled Pings disabled.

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
