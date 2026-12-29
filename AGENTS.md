# DeviceHive modernization — agent instructions

This is a public fork of DeviceHive Java Server. Work on the owner's modernization branch, not directly on master.

## Read before working
- PROJECT.md: scope and non-negotiable requirements.
- ARCHITECTURE.md: current and proposed topology; proposals are not implemented.
- ROADMAP.md: phase order and gates; select one approved issue only.
- DEVELOPMENT.md: build, test and Git workflow.
- docs/COMPATIBILITY.md and docs/SECURITY.md for any runtime/API/dependency change.
- docs/VERSION_AUDIT.md and docs/MIGRATION.md when touching infrastructure or persistence.
- docs/DEVELOPMENT_LOG.md: last tested state and handoff.
- Respect more specific AGENTS.md files if present.

## Rules
- Preserve public REST and WebSocket API paths, JSON contracts, JWTs, permission model, command/notification behavior, and existing device firmware compatibility unless the owner explicitly approves a breaking change.
- Never confuse RFC 6455 Ping/Pong sent by the Java frontend to IoT clients with Node.js proxy keepalives or application-level heartbeat messages.
- Preserve the fork's 10-minute frontend ping default until explicitly changed; use external configuration for new knobs.
- Prefer native Linux/systemd, minimum required services, measured resource reductions, and conservative, independently testable changes.
- Do not remove Kafka, ZooKeeper, Redis, Node proxy, plugin, or other components until dependency and runtime checks show the specific configuration works without them.
- Do not weaken authentication, authorization, TLS, validation, or isolation to get a build/test working. Do not expose internal services to the internet.
- Use a disposable test deployment and synthetic/restored sanitized data. Never run migrations against production or commit credentials, JWT secrets, real device identities, customer traffic, private infrastructure details, or backups. Public issues and logs must be sanitized.
- Validate actual source at the checked-out commit. Distinguish source facts, proposed changes, and measured results. Do not infer running Docker image contents from tag names.
- Inspect git status, branch and relevant source/tests before edits. Preserve unrelated changes. Keep changes small, do not alter existing Flyway migration scripts or checksums, and do not mass-upgrade dependencies without review.
- Write regression tests, run relevant Maven checks, inspect the diff (including git diff --check), and report actual results and blockers. A skipped test is not a passed test.
- Update relevant docs and development log with branch, issue, changes, evidence and next step. Use redacted output only.
- Ask for approval before commits, pushes, merges, deployments, production data changes, or moving to the next issue. A request to implement an issue permits local edits for that issue, not unrelated work.
- Use a feature branch based on native-modernization. Keep master stable. See DEVELOPMENT.md for handoff procedure.
