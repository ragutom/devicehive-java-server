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

## 2026-12-29 — DH-01 baseline build

- [GitHub issue #1](https://github.com/ragutom/devicehive-java-server/issues/1) was started on `feature/baseline-build` at `5a1e8bdb24de6cb34ff01afc0d724b15fd3a504e`. `git ls-remote` confirmed the same commit on `origin/native-modernization`. The build used a disposable `git archive` of that commit on Windows 10 amd64, with fresh Maven settings and a dedicated local repository.
- The shell resolved Oracle Java and `javac` 22.0.2, and `JAVA_HOME` pointed to OpenLogic OpenJDK 22.0.2. The first `mvn clean package -DskipTests` attempt stopped at command lookup because `mvn` was missing from `PATH` and the repository has no Maven wrapper. Selected the installed Eclipse Temurin JDK 17.0.7 for the build process and downloaded portable Apache Maven 3.9.11. The archive matched the published SHA-512 checksum. `java -version`, `javac -version`, and `mvn -version` confirmed the build toolchain. Maven Central and the POM's Swagger UI download were reachable during the build.

| Command | Observed result |
|---|---|
| `mvn clean package -DskipTests` | Exit 0. All 14 reactor projects succeeded. Tests were skipped. The compiler reported unchecked and deprecated API usage. |
| `mvn test` | Exit 0. All 14 reactor projects succeeded. Surefire 3.2.5 reported zero tests and produced no test reports. |
| `mvn -pl devicehive-frontend -am test` | Exit 0. All 11 reactor projects succeeded. Surefire reported zero tests and produced no test reports. |
| `java -cp <plugin-test-classpath> org.junit.runner.JUnitCore com.devicehive.service.PluginRegisterServiceTest` | Exit 0. JUnit 4.13.2 reported `OK (1 test)`. The classpath came from the plugin module's Surefire debug output (`mvn -o -X -pl devicehive-plugin -am test`, using the same local repository). The test uses mocked collaborators. |

Packaging produced 18 JARs in the respective modules' `target/` directories. The four observed Boot JARs were `devicehive-auth-4.1.0-boot.jar`, `devicehive-backend-4.1.0-boot.jar`, `devicehive-frontend-4.1.0-boot.jar`, and `devicehive-plugin-4.1.0-boot.jar`. It also produced `devicehive-common-4.1.0-shade.jar` and one unclassified `<module>-4.1.0.jar` for each of the 13 modules listed in the root POM.

Surefire selected `JUnitPlatformProvider`. The checked-in test classes use JUnit 4 and the resolved local repository contained no Vintage engine. The auth tests and backend, frontend, and Kafka test classes also carry `@Ignore`. The direct plugin run is the sole executed test. Service startup and native Linux runtime checks were outside this run.

Pending owner review of DH-01. Test discovery and the ignored suites need a separately reviewed follow-up. The working tree changes for this handoff are documentation only.

## Entry template
- Date / branch / issue / commit:
- Changes and decisions:
- Commands and actual results (redacted):
- Compatibility/security/benchmark evidence:
- Blockers or skipped tests:
- Next approved task:
