#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

fail() {
    printf 'Readiness failed: %s\n' "$1" >&2
    exit 1
}

if [[ ${1:-} == --help ]]; then
    printf 'Usage: bash %s\n' "${0##*/}"
    printf 'Check local staging services. Supply DEVICEHIVE_DB_USER, PGPASSFILE, and REDISCLI_AUTH.\n'
    exit 0
fi
(( $# == 0 )) || fail 'Use --help for usage.'

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
native_root=/opt/devicehive-native
kafka="$native_root/kafka_2.13-3.9.2/bin/kafka-broker-api-versions.sh"
node="$native_root/node-v22.24.0-linux-x64/bin/node"
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64

for executable in "$JAVA_HOME/bin/java" "$kafka" "$node"; do
    [[ -x $executable ]] || fail "Expected tool is missing: $executable"
done
for command in ss psql redis-cli timeout; do
    command -v "$command" >/dev/null || fail "Expected tool is missing: $command"
done
[[ -n ${DEVICEHIVE_DB_USER:-} && -n ${PGPASSFILE:-} && -r $PGPASSFILE ]] || fail 'Supply a database role and a private PostgreSQL password file.'
[[ -n ${REDISCLI_AUTH:-} ]] || fail 'Supply the staging Redis password through REDISCLI_AUTH.'

listeners=$(ss -H -ltn) || fail 'Could not inspect local TCP listeners.'
for port in 2181 3000 5432 6379 9092; do
    addresses=$(awk -v port="$port" '$4 ~ (":" port "$") {print $4}' <<< "$listeners")
    [[ -n $addresses ]] || fail "Port $port is not listening."
    while IFS= read -r address; do
        [[ $address == "127.0.0.1:$port" || $address == "[::1]:$port" || $address == "[::ffff:127.0.0.1]:$port" ]] \
            || fail "Port $port has a non-loopback listener."
    done <<< "$addresses"
done

java_version=$("$JAVA_HOME/bin/java" -version 2>&1) || fail 'Could not read the Java version.'
[[ $java_version == *'version "17.'* ]] || fail 'Java 17 is required.'
printf 'Java: %s\n' "${java_version%%$'\n'*}"

unset PGPASSWORD
pg_version=$(PGCONNECT_TIMEOUT=5 psql -X -w -qAt -h 127.0.0.1 -p 5432 -d devicehive \
    --username="$DEVICEHIVE_DB_USER" -c 'SHOW server_version' 2>/dev/null) || fail 'Authenticated PostgreSQL query failed.'
[[ $pg_version == 16.* ]] || fail 'Expected PostgreSQL 16.'
printf 'PostgreSQL: %s\n' "$pg_version"

redis=(redis-cli --raw -h 127.0.0.1 -p 6379 --user "${DEVICEHIVE_REDIS_USER:-default}")
[[ $(timeout 5s "${redis[@]}" PING 2>/dev/null) == PONG ]] || fail 'Authenticated Redis PING failed.'
redis_version=$(timeout 5s "${redis[@]}" INFO server 2>/dev/null | tr -d '\r' | awk -F: '$1 == "redis_version" {print $2}') || fail 'Redis version query failed.'
[[ $redis_version == 7.0.* ]] || fail 'Expected Redis 7.0.'
printf 'Redis: %s\n' "$redis_version"

zk_status=$(timeout 5s bash -c 'exec 3<>/dev/tcp/127.0.0.1/2181; printf srvr >&3; cat <&3' 2>/dev/null) || fail 'ZooKeeper server status failed.'
[[ $zk_status == *'Zookeeper version:'* && $zk_status == *'Mode: standalone'* ]] || fail 'Expected a standalone ZooKeeper server.'
printf '%s\n' "${zk_status%%$'\n'*}"

broker=$(timeout 15s "$kafka" --bootstrap-server 127.0.0.1:9092 2>/dev/null) || fail 'Kafka broker API query failed.'
[[ $broker == *'127.0.0.1:9092 (id:'* ]] || fail 'Kafka did not advertise the expected loopback address.'
printf 'Kafka broker API ready. CLI version: %s\n' "$("$kafka" --version)"

node_version=$("$node" --version) || fail 'Could not read the Node.js version.'
[[ $node_version == v22.24.0 ]] || fail 'Expected the pinned Node.js v22.24.0 runtime.'
printf 'Node.js: %s\n' "$node_version"
timeout 8s "$node" "$script_dir/proxy-health.mjs" || fail 'Internal WebSocket proxy health failed.'
