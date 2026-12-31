#!/usr/bin/env bash
set -euo pipefail

broker_cli=$1
for ((attempt = 1; attempt <= 12; attempt++)); do
    if output=$(timeout 8s "$broker_cli" --bootstrap-server 127.0.0.1:9092 2>/dev/null) &&
        [[ $output == *'127.0.0.1:9092 (id:'* ]]; then
        printf 'Kafka broker API is ready.\n'
        exit 0
    fi
    sleep 2
done
printf 'Kafka did not advertise its loopback listener before the readiness deadline.\n' >&2
exit 1
