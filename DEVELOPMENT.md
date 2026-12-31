# Development and handoff

## Local workflow
Open the existing cloned repository root in VS Code. Confirm origin points to ragutom/devicehive-java-server and review local changes:

```sh
git status
git remote -v
git fetch origin
git switch --track origin/native-modernization
```

If the branch already exists locally: git switch native-modernization; git pull --ff-only. Do not overwrite uncommitted work. Use a clean feature branch for each approved GitHub issue:

```sh
git switch -c feature/baseline-build
java -version
mvn -version
```

Use JDK 17 and Maven >=3.8.3 (root POM). Check `mvn -version` to confirm Maven is using JDK 17, especially if more than one JDK is installed. VS Code Java extension pack and Codex are recommended. Maven needs access to dependency repositories and Swagger UI download sources. See the [development log](docs/DEVELOPMENT_LOG.md) for the DH-01 baseline results.

```sh
mvn clean package -DskipTests
mvn test
mvn -pl devicehive-frontend -am test
git diff --check
git status
```

Commands are starting points, not known passing commands. Some tests require external services; inspect test configuration, run isolated components where feasible, record skipped/integration tests and why. Packaging with skipped tests is only a build smoke check. Discover actual JAR names/classifiers under target; expected version 4.1.0. Do not silently patch the upstream build to skip checks.

## Native test deployment

For the DH-03 preflight, verified staging downloads, and candidate service configuration, see the [native baseline guide](deploy/native/README.md).
Provision a disposable Ubuntu Server 24.04 LTS VM, install compatible PostgreSQL, Redis, Kafka/ZooKeeper and internal Node proxy (default profile); record exact versions and configuration. Use JDK 17 patched distribution, separate non-root units for frontend/backend/auth, external property files, private listeners, and TLS reverse proxy. No production IPs or credentials in committed examples.
Suggested external config syntax: --spring.config.additional-location=file:/etc/devicehive/frontend.properties (verify actual Boot behavior). Preserve servlet context paths with server.servlet.context-path and Jersey /rest mapping. Validate health/readiness and observed listening sockets. DH-03 includes prerequisite automation and a reproducible native baseline: version matrix, preflight, idempotent installation/configuration, service readiness checks, and repeat-install verification. Ubuntu Server 24.04 LTS is the approved target; initial amd64/x86-64 VM testing is proposed. Validate the package/artifact versions against the actual Java and Node proxy code; reject unsupported OS releases in preflight. Do not trust upstream README version ranges without checking actual compatibility. DH-11 handles final production application installer, upgrade and rollback packaging.

## Codex prompt — start a task
Read AGENTS.md, PROJECT.md, ARCHITECTURE.md, ROADMAP.md, DEVELOPMENT.md and relevant docs. Inspect git status and the selected issue. Work only on the selected issue. Report the plan and any ambiguity; implement changes only if requested. Run relevant tests, inspect git diff, update docs/DEVELOPMENT_LOG.md with evidence. Stop before committing, pushing, deploying or starting the next issue unless approved.

## Handoff
After review, commit only intended files on the feature branch, push, open a pull request into native-modernization, review test evidence, then merge when approved. A ChatGPT session can read committed GitHub content, not local uncommitted files/logs. Provide redacted local failures if needed. Pull with --ff-only before starting another task; keep master stable until a validated release is approved.
