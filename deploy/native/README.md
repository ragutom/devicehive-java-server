# DH-03 native baseline on Ubuntu 24.04 LTS

The target is a fresh, isolated Ubuntu Server 24.04 LTS amd64 VM. The interactive installer drives prerequisite installation, verified downloads, the Java build, systemd startup and readiness checks. Keep the baseline private while the dependency and security review is open. [DH-03 / issue #3](https://github.com/ragutom/devicehive-java-server/issues/3)

## Install from one command

Copy this installer directory from the reviewed DH-03 worktree to the disposable VM. Run from the checkout root:

```bash
bash deploy/native/install.sh --plan
sudo bash deploy/native/install.sh
```

`--plan` previews configuration without changing the host. The installer asks for the source, HTTPS hostname and ingress port, device API prefix, and auth prefix. The defaults select the published DH-02 commit with the 30-second Ping behavior, `localhost:8443`, `/api`, and `/auth`. It prints the source and service paths before asking you to type `INSTALL`.

Choose separate ports for DeviceHive API and Admin Console HTTPS/WSS (default `8443`), the optional client website (default `8444`), and the optional legacy device listener (default `8080`). Either HTTPS endpoint can use `443`. The installer rejects conflicts with another ingress listener or a reserved internal service port. It grants only the service using a port below 1024 permission to bind that port. Reruns reuse the saved ports.

On a fresh install, the **DeviceHive source** prompt accepts a GitHub HTTPS repository URL or a path to a local DeviceHive source folder. A GitHub build asks for the full commit SHA. Press Enter at both prompts to use the pinned fork and commit. For a local build, enter the folder that contains the top-level `pom.xml`. The installer snapshots the files as they are, including uncommitted edits, and excludes Git metadata and Maven `target` directories. Reruns use the saved source and reuse the snapshot if the local build needs to be retried. Both source options still need network access for prerequisites and build dependencies.

The installer uses signed Ubuntu APT repositories for the system packages. It masks the distribution PostgreSQL, Redis, and NGINX units on this dedicated VM so their default services cannot open listeners or collide with the installer-managed units. It pins and verifies Kafka, Node, Maven, and the internal proxy source, then runs `mvn clean package` as a separate build user. It shows a progress message and prints the log path before each build. Backend, auth, and frontend run as separate systemd identities. PostgreSQL uses peer administration and SCRAM for the local application login. Redis requires authentication. The installer generates secrets and replaces the seeded `dhadmin` password in its own freshly migrated database before starting auth and frontend.

The readiness phase checks prerequisites, backend migration and startup, both HTTPS info endpoints, the advertised frontend WSS URL, and loopback listener bindings. Test HTTPS from the VM with the generated certificate:

```bash
curl --cacert /etc/devicehive-native/tls/localhost.crt \
  https://localhost:8443/api/rest/info
sudo cat /etc/devicehive-native/admin-password
```

Use the selected hostname and port if you changed them. For a custom hostname, use `curl --resolve '<hostname>:<port>:127.0.0.1'` on the VM. The password file contains the initial `dhadmin` password. Treat it as a secret and use the generated certificate as the trust anchor only for this lab instance.

Rerun the same command after a recoverable error. It reads the saved plan from `/etc/devicehive-native/install.conf`, reuses completed stages, and preserves credentials, certificate, and data. If a managed configuration file has been edited, the installer reports the file and preserves the edit. Build output is retained under `/var/lib/devicehive-native-build/`, and runtime output goes to the systemd journal. A resumed install and repeat run passed on Ubuntu WSL, including TLS-verified administrator login, authenticated device listing, and a WSS upgrade. Acceptance still requires a clean Ubuntu Server VM rehearsal and command and notification round trips.

## Add the Admin Console

The standard installer asks `Install the Admin Console? [Y/n]` the first time it encounters a host with no saved Console choice. Press Enter to include it, or answer `n` for a core-only deployment. The installer saves the choice for reruns.

Use `--with-admin-console` to select the Console explicitly, including when adding it to an existing core-only deployment. Use `--without-admin-console` to skip it on a fresh or core-only host. Once installed, the Console stays enabled on reruns. Both options work with `--plan` to preview the selection.

Open `https://localhost:8443/admin/` from the staging machine, or forward the loopback HTTPS port through SSH. Use the hostname and port you selected during installation and trust the staging certificate. Sign in as `dhadmin` with the generated password or the password you have since set. The Console uses the recorded API and auth prefixes on the same HTTPS origin. An existing installer-managed NGINX configuration gains the Console route. A locally edited configuration requires review before the installer can add that route.

The installer verifies the official Admin Panel archive for commit `c5018726380391dd0c7c04f0de7c86e369ef9c23`, builds it under the unprivileged build account, and serves the static files through the existing loopback NGINX service. Dart Sass replaces the archived native Sass addon during the build. The staging build uses DeviceHive login and omits the external OAuth scripts and plugin navigation. The upstream Angular 5 application is a legacy dependency and requires a separate security review before any public exposure. [Official Admin Panel source](https://github.com/devicehive/devicehive-admin-panel/tree/c5018726380391dd0c7c04f0de7c86e369ef9c23)

## Host a client website

Run the standard installer and answer yes to **Enable a static client website?**. The installer asks for a folder name and a separate HTTPS port. For example, `customer-ui` and `8444` map `https://localhost:8444/` to `/var/www/devicehive-client/customer-ui/` when the certificate hostname is `localhost`. Use `bash deploy/native/install.sh --plan` to preview both values.

Enter `443` at the **Client website loopback HTTPS port** prompt to use the standard HTTPS URL, such as `https://localhost/`. Port 443 must be free on the Linux host and assigned to only one HTTPS listener.

After installing, publish the site's browser-ready files with `index.html` at the top level. Keep the files readable by NGINX and upload only assets intended for browsers. The installer saves the folder and port, and reruns preserve the published files. Adding the site to an existing deployment can briefly restart the managed NGINX service.

The site uses the installer's TLS certificate and listens on loopback. Trust the staging certificate in the browser and use SSH port forwarding for remote staging access. NGINX serves static files and directories. IIS server-side applications, `web.config` rewrite rules, and single-page app deep links that require a fallback need separate configuration. A different port is a different browser origin, so verify how the client reaches DeviceHive REST, auth and WebSocket endpoints before moving traffic.

## Connect legacy WebSocket devices

Answer yes to **Enable legacy devices without a Host header?** to enable the optional compatibility listener. For native Linux access, enter the IPv4 address of the Linux interface on the device network. The default `127.0.0.1` is suitable for local testing or forwarding from a WSL host. At **Legacy device WebSocket port**, keep the default **8080** for firmware that expects that port, or enter the port the devices use. The installer saves the address and port.

The listener accepts only a WebSocket handshake on the configured Device API path with no `Host` field. It adds a fixed `Host` from the installer settings and forwards to the NGINX gateway on loopback port 8082. It relays the upgraded connection and preserves authentication. The Java frontend uses private loopback port **8081** when this listener is enabled. The HTTPS site and browser WSS still require a valid `Host`. Restrict the device listener port to the intended device network at the host or network firewall.

On native Linux, the device connects at `ws://<linux-device-address>:<device-port>/api/websocket` with the default API path. On WSL 2 with the default loopback bind, point the Windows forward at the selected listener port. The external Windows port can remain 8080 for firmware that expects it.

### Standard device gateway for clients that send Host

Run the installer with `--with-device-ws` to enable a loopback WebSocket gateway on port 8082. The gateway accepts WebSocket upgrades at the configured Device API path and returns 404 for REST, auth and static site requests. The installer keeps the gateway enabled on reruns. The Java frontend and browser HTTPS/WSS listeners keep their existing ports.

On WSL 2, verify that Windows can reach the gateway with `Test-NetConnection 127.0.0.1 -Port 8082`. Forward TCP 8080 on the Windows LAN address to Windows loopback port 8082, and scope the inbound firewall rule to the device subnet. The device then uses `ws://<windows-lan-host>:8080/api/websocket` with the default API path. An existing firmware hostname must resolve to that LAN address for the device. Use the HTTPS/WSS route for browser connections.

## Versions under test

| Component | Candidate or observed artifact | Evidence |
|---|---|---|
| OS | Ubuntu Server 24.04 LTS amd64 | WSL check on Ubuntu 24.04.5 amd64. Clean Server VM pending. |
| Java | `openjdk-17-jdk-headless` `17.0.21.0.3+1-1~24.04.1` | Ubuntu APT candidate. DH-01 built DeviceHive 4.1.0 with Temurin 17 and Maven 3.9.11. |
| Maven | 3.9.11 | Pinned installer build tool with signature and SHA-512 verification. Runs under the build account. |
| PostgreSQL | `postgresql-16` `16.15-0ubuntu0.24.04.1` | APT candidate. All four DH-01 Boot JARs package JDBC 42.3.7 and Flyway 8.5.13. The DAO POM's declared JDBC version differs from the packaged driver. SCRAM login and migrations pending. |
| Redis | `redis-server` `5:7.0.15-1ubuntu0.24.04.5` | APT candidate. The Boot JARs package Redisson 3.17.7. ACL and cache behavior pending. |
| Kafka and ZooKeeper | Kafka `2.13-3.9.2` with bundled ZooKeeper | Archive checksum and Kafka release signature verified. Kafka 3.9 is the last release line with ZooKeeper mode. The application ships a 0.10.0.1 Kafka client, so verify the exact default-profile path. [Kafka 3.9 release](https://kafka.apache.org/blog/2024/11/06/apache-kafka-3.9.0-release-announcement/) · [Kafka advisories](https://kafka.apache.org/community/cve-list/) |
| Node.js | v22.24.0 on Linux x64 | Signed manifest and binary checksum verified. v22 is a Node.js LTS line. [Node.js release status](https://nodejs.org/en/about/previous-releases) |
| Internal proxy | `ded0f895dc4702838b0be6d4d6024350ae70b1ca` (`3.0.0` in `package.json`) | Exact archive SHA-256 verified. The upstream lockfile pins KafkaJS 2.1.0 while its manifest requests `^2.2.4`. The included patch reconciles the two KafkaJS entries and the lockfile's root dependency range using registry metadata. [Pinned source](https://github.com/devicehive/devicehive-ws-proxy/tree/ded0f895dc4702838b0be6d4d6024350ae70b1ca) · [KafkaJS metadata](https://registry.npmjs.org/kafkajs/2.2.4) |
| Reverse proxy | `nginx` `1.24.0-2ubuntu7.19` | APT candidate. TLS and routing tests pending. |

The APT versions are observations from the validation host. Check the signed Noble package indexes on the disposable VM and record the versions actually installed. `npm audit --omit=dev` on the reconciled proxy lockfile reported 11 production dependency findings (1 critical, 7 high, 3 moderate). The candidate requires a security review before any public deployment. Ubuntu provides different maintenance coverage for Main and Universe. [Ubuntu security maintenance](https://ubuntu.com/security/esm)

On Ubuntu WSL, an unprivileged loopback fixture ran Kafka and ZooKeeper with the supplied properties and Temurin 17.0.21.1. The patched proxy installed from its lockfile under Node 22.24.0. Both a fresh start and an orderly restart using the existing Kafka and ZooKeeper state passed the broker API and proxy topic-list probes. The three listeners were loopback-only. This exercised the transport prerequisites independently of systemd activation and DeviceHive application startup.

## Independent preflight and staging checks

```bash
bash deploy/native/preflight.sh
bash deploy/native/preflight.sh --plan
bash deploy/native/tests/preflight-test.sh
bash deploy/native/tests/install-test.sh
```

Preflight checks the Ubuntu release, architecture, systemd, Noble package candidates, and TCP port conflicts. `--plan` also simulates the package transaction. Run preflight before provisioning a fresh host. Use the readiness checks on an existing lab deployment.

Prepare separate exported GPG keyrings for the Kafka and Node release signers using their official key lists. Verify the fingerprints before trusting the keyrings. For the pinned artifacts the verified signing fingerprints were `D9472951E133753353DCE20D72E522CC9FCBBAC9` (Kafka) and `5BE8A3F6C8A5C01D106C0AD820B1A390B168D356` (Node). The script verifies the Kafka archive signature and Node's signed checksum manifest and checks the pinned digest for each of the three archives. Repeating the stage checks the existing files by digest. [Apache Kafka release keys](https://downloads.apache.org/kafka/KEYS) · [Node.js release keys](https://github.com/nodejs/release-keys)

```bash
mkdir -m 0700 "$HOME/devicehive-stage"
bash deploy/native/stage-artifacts.sh "$HOME/devicehive-stage" /path/to/kafka.gpg /path/to/node.gpg
```

On the authorized VM, unpack the verified archives in a private staging directory. Inside the extracted proxy source, use `git apply --check` and `git apply` with `patches/ws-proxy-kafkajs-lock.patch`, then use the pinned Node/npm runtime to run `npm ci --omit=dev --ignore-scripts`. Run installation under an unprivileged staging account from a clean extraction. If reusing a tree, `git apply --reverse --check` confirms the exact patch is already applied. Promote the prepared Kafka, Node, and proxy directories to the corresponding `/opt/devicehive-native/` paths in the supplied units only after verifying them. Keep the promoted files writable only by the administrator.

## Manual configuration reference

- Use a dedicated PostgreSQL 16 cluster. Review the sample config and HBA, create the `devicehive` database and a database-owning `devicehive` login with no cluster administration privileges, and provision a SCRAM password through a protected channel. Initialize a fresh database for the first run and preserve it on repeat runs. Maintain `schema_version` and `baselineOnMigrate=false`. Start the backend first and confirm Flyway completes before starting the other Java services. [PostgreSQL 16 authentication](https://www.postgresql.org/docs/16/auth-password.html)
- Bind Redis to loopback with protected mode enabled and provision its ACL outside Git. Copy the base Redisson YAML from the exact Java source into the protected configuration directory. Use `REDIS_MASTER_HOST=127.0.0.1` and `REDIS_MASTER_PORT=6379` for its address placeholders and supply Redis credentials through the deployment's secret mechanism. Validate the application command set and authentication for all three profiles before accepting the ACL.
- Put the candidate Kafka and ZooKeeper properties under `/etc/devicehive-native/`. The candidate systemd units create separate state and log directories through `StateDirectory` and `LogsDirectory`, use separate dynamic users, and order ZooKeeper before Kafka before the proxy. The proxy unit waits for a functional broker API before starting. The proxy uses `FRANZ.KAFKA_HOSTS` for its default communicator and explicitly binds to `127.0.0.1:3000`. Its internal proxy keepalive is independent of the Java frontend Ping schedule.
- Provide a common and a service-specific Spring properties file from `config/`. For each Java process pass `--spring.config.additional-location=file:/etc/devicehive-native/common.properties,file:/etc/devicehive-native/<service>.properties`, with `<service>` set to `backend`, `frontend`, or `auth`. Use separate service accounts and provide database credentials and the synthetic staging `JWT_SECRET` outside Git. The profiles are `ws-kafka-proxy-backend`, `ws-kafka-proxy-frontend`, and `ws-kafka-proxy`, respectively.
- Use the NGINX template for loopback TLS testing on port 8443 with a locally trusted test certificate for `localhost`. The manual example maps paths to the checked-in `/dh` routes. The interactive installer aligns the Java servlet context paths with the selected proxy prefixes so the frontend advertises the correct WSS URL. Confirm the deployment's actual public paths and effective idle timeouts before reusing them. Optional components remain subject to a separate usage and dependency check.

## Verification and retention

Once the prerequisite services are running, use `bash deploy/native/verify.sh` with `DEVICEHIVE_DB_USER`, a private `PGPASSFILE`, and `REDISCLI_AUTH` supplied through the staging secret mechanism. Set `DEVICEHIVE_REDIS_USER` if the ACL uses a named user. The checker examines listener isolation, runs an authenticated database query and Redis `PING`, reads ZooKeeper status and Kafka broker APIs, and lists topics through the internal WebSocket proxy to check its broker connection. Inspect each staged service's systemd journal locally and publish only sanitized results.

To complete acceptance on the disposable VM, record the package versions, run the prerequisite checks, and start backend, auth, and frontend with the stated profiles. Through the TLS reverse proxy, create a synthetic JWT, register a synthetic device, and verify authenticated command and notification round trips, including subscription delivery over WebSocket. Verify restart recovery and repeat provisioning with the same data, accounts and configuration. Record TLS trust, the listener bindings and effective timeouts. When retiring the fixture, stop and disable the test units and retain the PostgreSQL, Kafka, and ZooKeeper data until an explicit cleanup decision.
