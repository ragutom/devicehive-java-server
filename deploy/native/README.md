# DH-03 native baseline on Ubuntu 24.04 LTS

The target is a fresh, isolated Ubuntu Server 24.04 LTS amd64 VM. This directory provides a read-only preflight, verified artifact downloads, candidate config and service units, and infrastructure readiness checks. The package simulation and download checks also run on Ubuntu 24.04 WSL. Package installation, systemd activation, application startup, and repeat installation require a disposable VM rehearsal. Keep this baseline private while the dependency and security review is open. [DH-03 / issue #3](https://github.com/ragutom/devicehive-java-server/issues/3)

## Versions under test

| Component | Candidate or observed artifact | Evidence |
|---|---|---|
| OS | Ubuntu Server 24.04 LTS amd64 | WSL check on Ubuntu 24.04.5 amd64. Clean Server VM pending. |
| Java | `openjdk-17-jdk-headless` `17.0.21.0.3+1-1~24.04.1` | Ubuntu APT candidate. DH-01 built DeviceHive 4.1.0 with Temurin 17 and Maven 3.9.11. |
| Maven | 3.9.11 | DH-01 build tool. Install on the build host when using prebuilt Boot JARs. |
| PostgreSQL | `postgresql-16` `16.15-0ubuntu0.24.04.1` | APT candidate. All four DH-01 Boot JARs package JDBC 42.3.7 and Flyway 8.5.13. The DAO POM's declared JDBC version differs from the packaged driver. SCRAM login and migrations pending. |
| Redis | `redis-server` `5:7.0.15-1ubuntu0.24.04.5` | APT candidate. The Boot JARs package Redisson 3.17.7. ACL and cache behavior pending. |
| Kafka and ZooKeeper | Kafka `2.13-3.9.2` with bundled ZooKeeper | Archive checksum and Kafka release signature verified. Kafka 3.9 is the last release line with ZooKeeper mode. The application ships a 0.10.0.1 Kafka client, so verify the exact default-profile path. [Kafka 3.9 release](https://kafka.apache.org/blog/2024/11/06/apache-kafka-3.9.0-release-announcement/) · [Kafka advisories](https://kafka.apache.org/community/cve-list/) |
| Node.js | v22.24.0 on Linux x64 | Signed manifest and binary checksum verified. v22 is a Node.js LTS line. [Node.js release status](https://nodejs.org/en/about/previous-releases) |
| Internal proxy | `ded0f895dc4702838b0be6d4d6024350ae70b1ca` (`3.0.0` in `package.json`) | Exact archive SHA-256 verified. The upstream lockfile pins KafkaJS 2.1.0 while its manifest requests `^2.2.4`. The included patch reconciles the two KafkaJS entries and the lockfile's root dependency range using registry metadata. [Pinned source](https://github.com/devicehive/devicehive-ws-proxy/tree/ded0f895dc4702838b0be6d4d6024350ae70b1ca) · [KafkaJS metadata](https://registry.npmjs.org/kafkajs/2.2.4) |
| Reverse proxy | `nginx` `1.24.0-2ubuntu7.19` | APT candidate. TLS and routing tests pending. |

The APT versions are observations from the validation host. Check the signed Noble package indexes on the disposable VM and record the versions actually installed. `npm audit --omit=dev` on the reconciled proxy lockfile reported 11 production dependency findings (1 critical, 7 high, 3 moderate). The candidate requires a security review before any public deployment. Ubuntu provides different maintenance coverage for Main and Universe. [Ubuntu security maintenance](https://ubuntu.com/security/esm)

On Ubuntu WSL, an unprivileged loopback fixture ran Kafka and ZooKeeper with the supplied properties and Temurin 17.0.21.1. The patched proxy installed from its lockfile under Node 22.24.0. Both a fresh start and an orderly restart using the existing Kafka and ZooKeeper state passed the broker API and proxy topic-list probes. The three listeners were loopback-only. This exercised the transport prerequisites independently of systemd activation and DeviceHive application startup.

## Preflight and artifact staging

```bash
bash deploy/native/preflight.sh
bash deploy/native/preflight.sh --plan
bash deploy/native/tests/preflight-test.sh
```

Preflight checks the Ubuntu release, architecture, systemd, Noble package candidates, and TCP port conflicts. `--plan` also simulates the package transaction. Run preflight before provisioning a fresh host. Use the readiness checks on an existing lab deployment.

Prepare separate exported GPG keyrings for the Kafka and Node release signers using their official key lists. Verify the fingerprints before trusting the keyrings. For the pinned artifacts the verified signing fingerprints were `D9472951E133753353DCE20D72E522CC9FCBBAC9` (Kafka) and `5BE8A3F6C8A5C01D106C0AD820B1A390B168D356` (Node). The script verifies the Kafka archive signature and Node's signed checksum manifest and checks the pinned digest for each of the three archives. Repeating the stage checks the existing files by digest. [Apache Kafka release keys](https://downloads.apache.org/kafka/KEYS) · [Node.js release keys](https://github.com/nodejs/release-keys)

```bash
mkdir -m 0700 "$HOME/devicehive-stage"
bash deploy/native/stage-artifacts.sh "$HOME/devicehive-stage" /path/to/kafka.gpg /path/to/node.gpg
```

On the authorized VM, unpack the verified archives in a private staging directory. Inside the extracted proxy source, use `git apply --check` and `git apply` with `patches/ws-proxy-kafkajs-lock.patch`, then use the pinned Node/npm runtime to run `npm ci --omit=dev --ignore-scripts`. Run installation under an unprivileged staging account from a clean extraction. If reusing a tree, `git apply --reverse --check` confirms the exact patch is already applied. Promote the prepared Kafka, Node, and proxy directories to the corresponding `/opt/devicehive-native/` paths in the supplied units only after verifying them. Keep the promoted files writable only by the administrator.

## Candidate service configuration

- Use a dedicated PostgreSQL 16 cluster. Review the sample config and HBA, create the `devicehive` database and a database-owning `devicehive` login with no cluster administration privileges, and provision a SCRAM password through a protected channel. Initialize a fresh database for the first run and preserve it on repeat runs. Maintain `schema_version` and `baselineOnMigrate=false`. Start the backend first and confirm Flyway completes before starting the other Java services. [PostgreSQL 16 authentication](https://www.postgresql.org/docs/16/auth-password.html)
- Bind Redis to loopback with protected mode enabled and provision its ACL outside Git. Copy the base Redisson YAML from the exact Java source into the protected configuration directory. Use `REDIS_MASTER_HOST=127.0.0.1` and `REDIS_MASTER_PORT=6379` for its address placeholders and supply Redis credentials through the deployment's secret mechanism. Validate the application command set and authentication for all three profiles before accepting the ACL.
- Put the candidate Kafka and ZooKeeper properties under `/etc/devicehive-native/`. The candidate systemd units create separate state and log directories through `StateDirectory` and `LogsDirectory`, use separate dynamic users, and order ZooKeeper before Kafka before the proxy. The proxy unit waits for a functional broker API before starting. The proxy uses `FRANZ.KAFKA_HOSTS` for its default communicator and explicitly binds to `127.0.0.1:3000`. Its internal proxy keepalive is independent of the Java frontend Ping schedule.
- Provide a common and a service-specific Spring properties file from `config/`. For each Java process pass `--spring.config.additional-location=file:/etc/devicehive-native/common.properties,file:/etc/devicehive-native/<service>.properties`, with `<service>` set to `backend`, `frontend`, or `auth`. Use separate service accounts and provide database credentials and the synthetic staging `JWT_SECRET` outside Git. The profiles are `ws-kafka-proxy-backend`, `ws-kafka-proxy-frontend`, and `ws-kafka-proxy`, respectively.
- Use the NGINX template for loopback TLS testing on port 8443 with a locally trusted test certificate for `localhost`. It maps candidate external paths `/api/rest`, `/api/websocket`, and `/auth/rest` to the checked-in `/dh` routes. Confirm the deployment's actual public paths and effective idle timeouts before reusing them. The three Java services and all prerequisites stay on loopback. Optional components remain subject to a separate usage and dependency check.

## Verification and retention

Once the prerequisite services are running, use `bash deploy/native/verify.sh` with `DEVICEHIVE_DB_USER`, a private `PGPASSFILE`, and `REDISCLI_AUTH` supplied through the staging secret mechanism. Set `DEVICEHIVE_REDIS_USER` if the ACL uses a named user. The checker examines listener isolation, runs an authenticated database query and Redis `PING`, reads ZooKeeper status and Kafka broker APIs, and lists topics through the internal WebSocket proxy to check its broker connection. Inspect each staged service's systemd journal locally and publish only sanitized results.

To complete acceptance on the disposable VM, record the package versions, run the prerequisite checks, and start backend, auth, and frontend with the stated profiles. Through the TLS reverse proxy, create a synthetic JWT, register a synthetic device, and verify authenticated command and notification round trips, including subscription delivery over WebSocket. Verify restart recovery and repeat provisioning with the same data, accounts and configuration. Record TLS trust, the listener bindings and effective timeouts. When retiring the fixture, stop and disable the test units and retain the PostgreSQL, Kafka, and ZooKeeper data until an explicit cleanup decision.
