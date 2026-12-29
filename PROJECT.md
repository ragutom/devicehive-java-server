# DeviceHive native modernization

## Background
Existing production deployment uses DeviceHive Docker 3.5-era images and long-lived IoT device WebSocket clients. The owner wants to replace Docker with native Java Linux services, reduce RAM/CPU and unnecessary network traffic, and improve security without requiring firmware changes. The exact deployed image digests, server configuration and device matrix still need to be inventoried privately.

Repository: https://github.com/ragutom/devicehive-java-server
Upstream: https://github.com/devicehive/devicehive-java-server
Starting point: fork master, four commits ahead of upstream v4.0 (8f30cf53c30372886e1893876698fbdd455ea4a6). Root Maven version is 4.1.0 despite release tag v4.0. The fork had a 10-minute Java frontend Ping schedule and customized plugin Flyway properties. Preserve the plugin Flyway properties.

## Goals
1. Reproducible Java 17/Maven build and isolated native Linux baseline.
2. Externally configurable server-originated WebSocket control Ping interval with a 30-second default and `0` to disable scheduled Pings.
3. Measure and reduce resources (total guest/process memory, CPU, disk, connection scaling), not just Docker daemon overhead.
4. Validate optional components, direct Kafka profiles, and eventually a supported KRaft broker without Node proxy or ZooKeeper where feasible.
5. Maintain a secure public-facing deployment with supported dependencies and least privilege.
6. Migrate PostgreSQL and existing JWT signing continuity safely; preserve production data and rollback options.
7. Provide repeatable systemd installation, upgrade, monitoring and recovery documentation.

## Non-goals
No wholesale rewrite; no firmware or public protocol change; no new dashboard/UI; no production cutover during initial phases. Do not presume all optional services are unused. Do not treat a newer upstream release as a security endorsement.

## Success
A versioned release with tested installation on Linux, side-by-side functional parity against the existing deployment, supported or explicitly risk-reviewed dependency stack, verified migration and rollback, and documented resource benchmarks under equivalent device workload. The owner approves every production change.

See ROADMAP.md for issue order, ARCHITECTURE.md for design, docs/COMPATIBILITY.md and docs/SECURITY.md for acceptance constraints.
