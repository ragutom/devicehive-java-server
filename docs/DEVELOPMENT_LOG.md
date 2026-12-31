# Development log

## 2026-12-31 — Modernization branch consolidation

- Integrated DH-01 baseline results, DH-02 configurable frontend WebSocket Ping, and DH-03 native installer work into `native-modernization`. Set up `feature/active-development` for the next approved task.
- The combined branch passed Bash syntax, installer, preflight, and Node WebSocket relay checks. An isolated offline build with Java 17 and Maven 3.9.11 passed `clean package`. Surefire executed six frontend tests with zero failures, errors, or skips. The clean Ubuntu Server VM rehearsal remains pending.

## DH-03 configurable ingress ports

- Added an installer choice for the legacy device listener port and enabled selectable privileged ports for DeviceHive HTTPS/WSS and the client website. Defaults remain 8443, 8444, and 8080 respectively. Validation rejects shared or reserved service ports. The listener, NGINX forwarding headers, and readiness checks use the selected port. Earlier installs with only a saved legacy listener address continue to use 8080.
- Bash and Node regression tests passed. An isolated Linux test verified DeviceHive HTTPS/WSS on 443, client HTTPS on 9444, and a hostless device handshake on 18080. A read-only WSL plan preserved its saved 8443, 443, and 8080 selections. The updated installer has yet to be applied to staging.

## DH-03 optional hostless legacy device ingress

- On `feature/native-prerequisites`, added a default-off installer prompt for legacy device handshakes without `Host` on TCP 8080. The listener binds to the saved Linux IPv4 address, supplies a fixed authority upstream, and rejects client-supplied `Host`, forwarding headers and requests outside the device WebSocket route. With the option enabled, NGINX uses the Java frontend on loopback port 8081, and the browser TLS listeners explicitly require `Host`. [Installer guide](../deploy/native/README.md#connect-legacy-websocket-devices-on-port-8080)
- Bash installer regressions and Node relay tests passed. An isolated Linux network test used a selected IPv4 address, the port 8080 listener, generated NGINX configuration and a synthetic frontend. It returned 101 for a hostless upgrade, 400 for a supplied or empty Host, and enforced Host on TLS ports 443 and 8443. The installer readiness probe also observed a hostless 101.
- Applied the approved change to the WSL staging instance. The Java frontend moved to loopback port 8081. The new listener returned 101 for the captured legacy handshake and 400 for supplied or empty Host. Browser WSS on 8443 and the HTTPS site on 443 passed verification with Host, and both rejected requests without it.
- Switched the Windows LAN port 8080 forward from loopback 8082 to loopback 8080. Probes through the Windows LAN address returned 101 without Host and 400 with Host. Confirmed the 443 and 8443 forwarding targets. Kept the WSL session open temporarily for a physical device test.

## DH-03 legacy WebSocket gateway on WSL

- On `feature/native-prerequisites`, added `--with-device-ws` to configure a loopback NGINX gateway on port 8082 for legacy devices. The gateway accepts upgrades only at the configured WebSocket path and lets the Windows host forward LAN port 8080 without exposing the Java frontend's REST routes. [WSL device access](../deploy/native/README.md#connect-legacy-websocket-devices-from-a-wsl-host)
- Bash syntax and installer regressions passed. Applied the gateway to the authorized WSL staging instance. The local gateway returned 101 for a valid WebSocket handshake, 426 for a plain HTTP request to the WebSocket path, and 404 for the REST path.
- Updated the Windows port 8080 forward to the gateway and configured a device-subnet firewall rule. A probe to the Windows LAN address returned the same 101, 426 and 404 responses. Browser WSS on port 8443 still returned 101 and the HTTPS info endpoint returned 200. A separate physical device has yet to be tested.

## 2026-12-31 — DH-03 source selection and build status

- On `feature/native-prerequisites`, added GitHub HTTPS and local folder sources to the native installer. GitHub builds use an exact commit. Local builds use a saved snapshot of the working files, excluding Git metadata and Maven output. The installer continues to read the original settings format and prints a progress message and log location before each build. [Installation guide](../deploy/native/README.md#install-from-one-command)
- Bash syntax and installer regressions passed, including a local path with spaces, snapshot reuse on retry, and rejection of a non-GitHub source URL. Read-only plans verified fresh GitHub and local selections and reuse of an older installation's saved source.
- An isolated local snapshot built with Java 17 and Maven 3.9.11 using offline `clean package` and a copy of the cached dependencies. The build packaged backend, auth, and frontend Boot JARs in 39.850 seconds. Surefire reported zero tests executed. No staging services were changed.

## 2026-12-31 — DH-03 optional client website

- On `feature/native-prerequisites`, added a default-off client website prompt to the native installer. It saves a validated folder name and port, creates a document root under `/var/www/devicehive-client/`, and adds a separate loopback HTTPS server to the managed NGINX configuration. [Client website installation](../deploy/native/README.md#host-a-client-website)
- Ubuntu WSL passed Bash syntax and installer regression tests for selection, invalid or occupied ports, rendered routes, reruns, and preservation of existing site files and local NGINX edits. A read-only plan printed the chosen URL and directory. An isolated NGINX process passed TLS, HTML and CSS delivery, missing-file handling, and blocked access to IIS configuration and symlinked files.
- The staging deployment has yet to receive this change. Before moving traffic, test the actual IIS site's published output, routing and DeviceHive API connections on Linux.
- Added standard HTTPS port 443 for the optional client site, with a conditional systemd drop-in granting NGINX `CAP_NET_BIND_SERVICE`. Bash checks and installer regressions passed. The read-only plan showed the client on 443 alongside DeviceHive on 8443, and an isolated non-root systemd process bound loopback port 443 with that capability.

## 2026-12-30 — DH-03 Admin Console integration

- Added `--with-admin-console` on `feature/native-prerequisites` in the DH-03 worktree. A separate build script verifies and builds the official Admin Panel release source at `c5018726380391dd0c7c04f0de7c86e369ef9c23` using the existing Node 22 runtime, the upstream npm lockfile, and a pinned Dart Sass build dependency. The Console uses same-origin API and auth paths. The bundle excludes the external OAuth scripts and plugin navigation. [Installer options](../deploy/native/README.md#add-the-admin-console)
- The installer route tests confirmed that `/admin/` can be added without replacing operator-edited NGINX configuration or changing existing API paths. Headless Edge rendered the login form in an isolated static-file fixture. On the owner-approved staging deployment, `/admin/`, `/admin/login`, and their JavaScript and CSS assets passed TLS checks. The DeviceHive login API and authenticated device listing passed through the same origin.
- A repeat install reused the built static bundle and left the NGINX process running. The Console is served on the existing loopback HTTPS endpoint. The legacy browser dependencies remain subject to security review before public deployment.
- Integrated the Console into the standard installer with a default-yes prompt and a saved preference. Bash syntax and installer regression tests passed on Ubuntu WSL, covering default selection, opt-out, explicit opt-in after a saved opt-out, and preservation of a previously installed Console. The read-only plan on the existing staging installation showed the Console at `/admin/`. [Installer options](../deploy/native/README.md#add-the-admin-console)
- Checked the prerequisites for optional plugin management. The Java plugin service defaults to port 8110 and connects to a plugin-enabled proxy on port 3001. The core installer stages three Java services and runs its existing RPC proxy with plugin management disabled. Before enabling the Console's Plugins view, validate the optional service and dedicated proxy on loopback with synthetic plugin registration, authentication and message delivery.

## 2026-12-30 — DH-03 interactive installation

- Added `deploy/native/install.sh` to `feature/native-prerequisites` based on `b2cfc589`. It asks for the source SHA, HTTPS hostname and port, and API prefixes, then confirms the plan before privileged changes. It provisions packages, verifies pinned downloads, builds as a dedicated user, generates staging credentials and a certificate, and starts the managed services on loopback. The saved plan, credentials and data carry through repeat invocations. [Installer instructions](../deploy/native/README.md#install-from-one-command)
- The Ubuntu WSL build fixture used a checksum-verified portable Temurin 17 JDK and the installer’s signed Maven 3.9.11 distribution. The exact build stage fetched published DH-02 commit `1ef20c0f`, reused verified Kafka/Node/proxy archives, installed the reconciled proxy lockfile, and ran `mvn clean package` successfully. It produced backend, auth, and frontend Boot JARs. Surefire ran six frontend tests with zero failures, errors or skips. The existing JUnit 4 suites remained undiscovered.
- Ubuntu WSL passed the read-only plan, Bash syntax checks, preflight regression tests, and installer tests for invalid settings, TLS rendering, rerun behavior and preservation of edited files.
- Resumed the owner-approved Ubuntu 24.04 staging install after the proxy's first Kafka metadata request failed while the broker was starting. Added a bounded readiness retry for the proxy, configured Hibernate's Redisson region factory to use the same authenticated Redis configuration as Spring, and corrected administrator bootstrap to target Flyway's `dh_user` table. PostgreSQL 16.16 applied all 39 migrations through v3.4.12.
- The resumed install and a repeat invocation both exited successfully. The staging checks passed for authenticated PostgreSQL and Redis access, broker and proxy readiness, generated TLS trust, administrator login, authenticated device listing, the advertised WSS URL, and a WebSocket upgrade. The clean Ubuntu Server VM rehearsal and command/notification round trips remain pending.

## 2026-12-30 — DH-03 upstream package experiments

- The read-only APT simulation found no upgrades for the installed Java 17, PostgreSQL 16, Redis and NGINX packages in the staging VM's cached Noble indexes.
- A temporary build with signature- and checksum-verified Maven 3.10.3 and Ubuntu JDK 17.0.21.1 packaged the published DH-02 commit `1ef20c0f` successfully. Surefire reported 57 tests, of which seven passed and 50 were skipped, with zero failures or errors. The seven executed tests were the six frontend tests and the plugin registration unit test.
- In a separate loopback proxy process with the same reconciled npm lockfile, verified Node.js 24.24.0 passed the read-only Kafka topic-list check. Node.js 26.15.1 failed on startup because `buffer-equal-constant-time` reads the `SlowBuffer` API removed in Node.js 25. The temporary proxy port was released, and the installed staging HTTPS info endpoint returned 200. These are candidate results. The installer still pins Maven 3.9.11 and Node.js 22.24.0. [Node.js API removal](https://nodejs.org/api/deprecations.html#dep0030-slowbuffer)

## 2026-12-29 — DH-03 native prerequisite validation

- Started `feature/native-prerequisites` in a separate worktree from `origin/native-modernization` at `5a1e8bdb24de6cb34ff01afc0d724b15fd3a504e`. Added the read-only preflight and APT plan, signed artifact staging, candidate configuration and systemd units, and infrastructure readiness probes. [DH-03 / issue #3](https://github.com/ragutom/devicehive-java-server/issues/3)
- Ubuntu 24.04.5 amd64 WSL reported systemd as PID 1. The final APT simulation resolved Java 17, PostgreSQL 16, Redis 7.0 and NGINX 1.24 with 22 new packages, two upgrades and zero removals on that host. Bash syntax checks and preflight regression tests passed. Kafka and Node signature verification, all three pinned artifact digests, and repeated download-stage validation passed. `systemd-analyze verify` accepted the candidate units with executable paths adjusted to the extracted test artifacts. [Native baseline guide](../deploy/native/README.md)
- The four DH-01 Boot JARs package PgJDBC 42.3.7. The proxy's untouched lockfile failed `npm ci` because KafkaJS was locked to 2.1.0 while the manifest required `^2.2.4`. The KafkaJS-only lockfile patch passed `npm ci --omit=dev --ignore-scripts`. An npm production dependency audit reported 11 findings, including 1 critical and 7 high.
- The temporary WSL fixture passed the Kafka 3.9.2 broker API and internal proxy topic-list checks on Temurin 17.0.21.1 and Node 22.24.0. Ports 2181, 9092 and 3000 were loopback-only. Starting the proxy before Kafka was ready proved unreliable. Stopping Kafka and ZooKeeper together left a stale broker registration on the next start. Waiting for broker readiness and stopping proxy, Kafka, then ZooKeeper produced a successful restart with the existing state. The fixture processes stopped after testing.
- Pending a clean, authorized Ubuntu Server VM for the privileged package and configuration steps, full repeat-install rehearsal, PostgreSQL/Redis authentication, NGINX TLS, Java startup, and synthetic authenticated API smoke tests. No packages were installed on the WSL host, and the application source and Flyway migrations were untouched.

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
