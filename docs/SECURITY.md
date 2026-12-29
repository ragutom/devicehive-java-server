# Security requirements and review queue

Public-facing IoT service: treat the internet and all device input as untrusted. This is a public repository; record generic risks and synthetic examples only. Keep deployment inventory, exploitable private findings, actual device identifiers, secrets and captures outside GitHub.

## Dependency review
Generate Maven effective POM, full dependency trees and SBOM from the exact candidate revision. Scan resolved dependencies and runtime components using maintained vulnerability data; record date, affected versions, reachability, fixes and accepted residual risk. Review Java distribution, Spring Boot/Security/Framework, HTTP server/Jersey, Kafka/client/admin, ZooKeeper, Redisson and serialization, PostgreSQL JDBC, JWT library, old logging pins, Swagger UI, and Node proxy/transitive packages if retained. Verify vendor support and CVEs from authoritative sources; pin tested updates. Upgrade in coherent batches; Spring Boot 3+/Jakarta migration is potentially breaking and requires separate testing. No public deployment of an unsupported/unreviewed stack simply because it builds.

## Network and service boundaries
- Expose only approved HTTPS/WSS ingress (443; optional HTTP redirect/certificate port) with valid TLS certificates. Restrict SSH to management networks. Bind internal Java, Kafka, ZooKeeper, PostgreSQL, Redis and proxy ports privately; firewall them; confirm from actual remote tests.
- Use separate non-root systemd identities, minimal privileges, protected secret files, validated filesystem permissions and appropriate service hardening. Test writable paths, backups and shutdown before enforcing restrictive options. No Docker socket or root access.
- Review reverse-proxy forwarded host/scheme, URL paths, idle timeout vs Ping schedule, long-lived connection limits and request size/rate limits. Apply limits without breaking representative device bursts. Test TLS and WSS upgrades.
- Audit authorization (including tenant/device isolation), JWT expiry/refresh, signing strength and secret continuity. Never log credentials or tokens, including shell xtrace, debug logs or request bodies.
- Review wildcard CORS/origin behavior, including SimpleCORSFilter and WebSocketConfig. Constrain browser origins where compatible; do not assume Origin is authentication or reject legacy non-browser clients blindly.
- Review diagnostic endpoints (/info/cache, /info/config/cluster and corresponding WS actions server/cacheInfo, cluster/info), actuator/health exposure, error bodies, and API docs. Verify end-to-end authorization; method-level permitAll alone is not proof of public reachability. Restrict diagnostics without breaking client-facing server/info.
- Review Redis serialization (SerializationCodec) and all untrusted deserialization paths; strictly isolate cache/broker and evaluate safe codec change with compatibility tests.
- Keep audit logs protected and useful; never publish raw production logs or network captures. Use synthetic fixture IDs and approved test targets.

## Release evidence
Record dependency scan/SBOM, threat model, authorized staging security test, external port scan, TLS/config test, authenticated/unauthenticated behavior, role/tenant isolation, relevant negative tests, known risk disposition, backup/recovery, and owner sign-off. Current status: design/review queue only; no penetration test or production scan conducted.
