# Tagged source audit: 3.5.0 vs v4.0

Prior source review: upstream devicehive/devicehive-java-server. These are source facts and follow-up candidates, not a resolved dependency scan, built distribution, running-image inventory, or compatibility certification.

- [3.5.0 commit](https://github.com/devicehive/devicehive-java-server/tree/ed70be82db9d050544cd3ca21d66905efca9ac88)
- [v4.0 commit](https://github.com/devicehive/devicehive-java-server/tree/8f30cf53c30372886e1893876698fbdd455ea4a6)
- [Tag comparison](https://github.com/devicehive/devicehive-java-server/compare/3.5.0...v4.0)
- [Fork comparison to exact upstream commit](https://github.com/ragutom/devicehive-java-server/compare/8f30cf53c30372886e1893876698fbdd455ea4a6...master)
- [3.5.0 POM](https://github.com/devicehive/devicehive-java-server/blob/3.5.0/pom.xml)
- [v4.0 POM](https://github.com/devicehive/devicehive-java-server/blob/v4.0/pom.xml)

Upstream v4.0 is 39 commits ahead of 3.5.0 and reports Maven version 4.1.0. The fork master was four commits ahead of v4.0 at handoff, with two changed files. The upstream tag was not resolved directly in the fork's GitHub API; compare via SHA.

| Area | 3.5.0 | v4.0 |
|---|---|---|
| Java | 8 | 17 |
| Spring Boot | 1.5.7.RELEASE | 2.7.5 |
| Cache | Hazelcast | Redisson 3.17.7 / Redis |
| Build | earlier Maven plugins | Maven >=3.8.3, modernized compiler/packaging |
| WebSocket control ping | every 30 seconds | unchanged |
| Kafka client | legacy | still 0.10.0.1 |
| PostgreSQL JDBC | legacy | still 9.4-1201-jdbc4 |
| JWT library | JJWT 0.7.0 | still JJWT 0.7.0 |
| Logging pins | old | SLF4J 1.7.5 / Logback 1.1.3 |

Other v4.0 pins: ZooKeeper 3.8.0, Guava 31.1-jre, Apache HTTPClient 4.5.14, Swagger 1.6.6, Swagger UI 2.2.8. Boot BOM versions include Spring Framework 5.3.23, Spring Security 5.7.4, Hibernate 5.6.12, Flyway 8.5.13, Undertow 2.2.20 and Jersey 2.35; explicit overrides may alter the actual resolved dependency graph. Confirm with Maven dependency:tree/effective-pom and an SBOM. Spring Boot 2.7 is an old generation; verify current vendor support and advisories before selecting targets. Do not assume a patched JDK alone fixes application vulnerabilities.

DH-03 inspected the DH-01 Boot JARs from fork commit `5a1e8bdb`. Backend, frontend, auth, and plugin all package PostgreSQL JDBC 42.3.7, Flyway 8.5.13, Redisson 3.17.7, the Kafka client 0.10.0.1, and the ZooKeeper client 3.8.0. The JDBC version in these artifacts differs from the 9.4 declaration in the DAO POM. [Native baseline matrix](../deploy/native/README.md#versions-under-test)

## Device-facing keepalive
Both tag versions of [SessionMonitor.java](https://github.com/devicehive/devicehive-java-server/blob/v4.0/devicehive-frontend/src/main/java/com/devicehive/websockets/util/SessionMonitor.java) use cron 0/30 * * * * * and send new PingMessage() to all open registered sessions. The WebSocket handler registers connections and logs received Pong frames; this is RFC 6455 control traffic, observable even with no browser active. The old websocket.ping.timeout database setting was explicitly removed by V3_0_6__configuration_table_update.sql.
Fork master uses cron `0 0/10 * * * *` (10-minute wall-clock schedule). DH-02 changes the default to every 30 seconds and exposes `dh.websocket.ping.cron` in the frontend. A value of `0` disables scheduled Pings. See the [configuration and staging checks](COMPATIBILITY.md#frontend-websocket-ping-configuration).
Node ws-proxy WEB_SOCKET_PING_INTERVAL_SEC (PROXY.WEB_SOCKET_PING_INTERVAL_SEC in its older version) is distinct and does not change the Java frontend's Ping schedule.

## Profiles and infrastructure
See ARCHITECTURE.md. Default transports via Node internal proxy; alternative direct Kafka rpc-server/rpc-client code exists but requires runtime validation, particularly auth config and competing beans. KafkaRpcTopicService uses AdminUtils/ZkUtils/ZkClient, requiring a legacy ZooKeeper-compatible path unless updated. Direct mode by itself cannot eliminate ZooKeeper.
Redis uses single-server Redisson configuration; replicas are not inherently required. Several optional services can potentially be omitted; inventory deployment dependencies first.
Existing Docker compose configurations do not necessarily reflect the exact tagged Java source or the deployed image digests. Some compose versions reference Redis with 3.5.0 image tags even though upstream 3.5.0 source uses Hazelcast. The older Node proxy tag and newer compose use different Kafka environment key conventions. Verify actual images and config privately.

## Compatibility and persistence
WebSocketRequestProcessor.java and JWT token generator/secret service were unchanged across the compared tags. This is evidence of likely protocol continuity, not full compatibility. Test old tokens, refresh, endpoints, long-lived connections, query filtering/order and command/notification flows. Redis notification/command TTL config (120 seconds) replaces Hazelcast; different cache iteration/pagination may affect ordering. Cache contents and live subscriptions are not preserved by PostgreSQL dumps.
The additional v4.0 SQL migration is [V3_4_12__recreate_configuration_table_id_added.sql](https://github.com/devicehive/devicehive-java-server/blob/v4.0/devicehive-rdbms-dao/src/main/resources/db/migration/V3_4_12__recreate_configuration_table_id_added.sql). It replaces name PK with serial id PK; verify name uniqueness and downstream assumptions. Fork plugin sets spring.flyway.baselineOnMigrate=false and spring.flyway.table=schema_version. Verify all services' effective settings and do not change historical checksums.
Context path configuration is now server.servlet.context-path rather than server.context-path; explicitly preserve deployed API paths, Jersey /rest, forwarded scheme and advertised WebSocket URL.

## Gaps
No build, runtime tests, image digest audit, exact SBOM, CVE scan, actual device tests, database clone migration, or performance benchmarks have been performed at documentation handoff. All must be tracked as distinct evidence.
