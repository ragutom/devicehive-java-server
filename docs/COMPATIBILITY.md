# Compatibility contract and regression matrix

Existing physical IoT clients must continue working without firmware changes. Use the actual deployed 3.5-era image/API as gold baseline, not an assumed tag. Capture sanitized protocol fixtures and representative hardware/firmware privately.

| Test | Required result |
|---|---|
| Public URLs and WSS upgrade | Same URL paths, correct TLS/scheme and advertised endpoints |
| Authentication | Old valid JWTs still function under preserved effective secret; invalid/expired tokens rejected; refresh and permission isolation correct |
| Device registration and lookup | Existing identifiers, network/device type associations and response schema retained |
| Notifications | Subscribe/list/insert, filters, data/ordering and reconnect semantics match baseline |
| Commands | Insert/get/update/subscribe, wait/timeout and delivery/status transitions match baseline |
| WS control frames | Server Ping opcode 9, device Pong opcode 10; default 10-minute fork schedule, configurable override without rebuild; actual wall-clock timing verified |
| Idle behavior | Survive intended idle interval and intermediary timeout; reconnection works after expected disconnect |
| REST/WS error contracts | Status codes, action names, request IDs, message schema and validation match legacy client expectations |
| Multiple devices | Correct routing, isolation, concurrent responses, ordering/pagination, no cross-device leaks |
| Restart and failover | Recover subscriptions as supported by baseline; document volatile state behavior; no silent command loss |
| Cache transition | Validate Redis TTL and ordering vs Hazelcast on equivalent workloads |
| DB migration | Durable IDs, permissions, associations, tokens and configuration retained; row and constraint checks |
| Optional component removal | No regressions for features actually used |
| Resource and security | Matched workload benchmark and auth/negative/security checks pass |

Source comparison indicated WebSocketRequestProcessor and JWT generation/secret logic unchanged across tags; not proof of full compatibility. Test both REST and WS actions actually used by the deployment. Require a representative idle hardware device, command/notification round trips, reconnects, and migrated data on isolated staging before declaring parity. Document version, expected/actual results, pass/fail/skipped, and redacted evidence in development log. No tests yet run.
