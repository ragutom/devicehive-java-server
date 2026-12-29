# Architecture

## Source baseline (v4.0/fork)
The default architecture is a set of Java Spring Boot services, not a single JAR. Native Linux packaging changes operational isolation; it does not automatically reduce JVM heap requirements.

```mermaid
flowchart TD
  D[Existing IoT devices / API clients] --> N[NGINX TLS reverse proxy]
  N --> F[Java frontend 8080]
  N --> A[Java auth 8090]
  F --> P[Internal WebSocket Kafka proxy 3000]
  A --> P
  B[Java backend 8000] --> P
  P --> K[Kafka 9092]
  K --> Z[ZooKeeper 2181]
  B --> DB[PostgreSQL 5432]
  B --> R[Redis 6379]
```

Diagram is conceptual, not exhaustive (verify individual service DB/cache connections and listen ports from configuration). Default Spring profiles: backend ws-kafka-proxy-backend; frontend ws-kafka-proxy-frontend; auth ws-kafka-proxy. Single Redis instance is supported by the v4.0 Redisson singleServerConfig (REDIS_MASTER_HOST and REDIS_MASTER_PORT). Plugin service (8110), separate external proxy (3001), optional MQTT, monitoring and replica/topologies are deployment-dependent; omit only after usage check.

Public ingress: HTTPS/WSS 443, optional 80 for redirect/certificate handling. SSH restricted to management. All service ports private; loopback for co-located services. Preserve actual deployed paths (likely /api/rest, /api/websocket, /auth/rest); servlet context defaults differ, so configure explicitly. Do not confuse internal proxy route with device-facing WebSocket.

## Incremental target (NOT implemented)
```mermaid
flowchart TD
  D[Devices and API clients] --> N[NGINX TLS]
  N --> F[Java frontend]
  N --> A[Java auth]
  F <--> K[Kafka KRaft]
  A <--> K
  B[Java backend] <--> K
  B --> DB[PostgreSQL]
  B --> R[Redis]
```
A direct Kafka transport path exists in source: backend rpc-server; frontend/auth rpc-client. Verify configuration, bean selection, topic creation, request/response delivery, subscriptions and restart recovery before removing Node proxy. KafkaRpcTopicService uses ZooKeeper-era AdminUtils/ZkUtils/ZkClient; direct mode alone does NOT remove ZooKeeper. Modernize broker/client/admin support and test KRaft in a separate phase. Avoid bundling Kafka and Spring/Jakarta migrations in one change.

## Deployment assumptions to verify
- Dedicated Linux VM (Proxmox is an option), non-root service identities, private dependency ports, systemd service supervision, external configs/secrets.
- Start with documented default profile and sufficient RAM (e.g. 6–8 GB guest for baseline, not a measured requirement). Compare per-service RSS/PSS, total guest RAM, JVM heap, CPU, p95 latency, active clients, disconnects and disk.
- Existing Docker scripts request frontend/backend Xms1G/Xmx2G each and auth/plugin Xms128m/Xmx256m each. Those are allocations, not measured usage. Tune one service at a time, including executor and RPC threads; keep GC, queues, timeouts and load under observation.
- Do not choose PostgreSQL, Redis or Kafka package versions solely from the old sample stack. Select supported versions compatible with validated Java dependencies. See docs/VERSION_AUDIT.md and docs/SECURITY.md.
