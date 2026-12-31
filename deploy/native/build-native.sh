#!/usr/bin/env bash
set -euo pipefail
umask 022

(( EUID != 0 && $# == 4 )) || { printf 'Run the build stage with the dedicated unprivileged account.\n' >&2; exit 2; }
[[ -x ${JAVA_HOME:-}/bin/javac ]] || { printf 'JAVA_HOME must point to a JDK.\n' >&2; exit 2; }
tools=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=$1 archives=$2 repository=$3 revision=$4
kafka_fingerprint=D9472951E133753353DCE20D72E522CC9FCBBAC9
node_fingerprint=5BE8A3F6C8A5C01D106C0AD820B1A390B168D356
maven_fingerprint=84789D24DF77A32433CE1F079EB80E92EB2135B1
maven_archive=apache-maven-3.9.11-bin.tar.gz
maven_url="https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.9.11/$maven_archive"
maven_sha=bcfe4fe305c962ace56ac7b5fc7a08b87d5abd8b7e89027ab251069faebee516b0ded8961445d6d91ec1985dfe30f8153268843c89aa392733d1a3ec956c9978
proxy_revision=ded0f895dc4702838b0be6d4d6024350ae70b1ca
kafka=kafka_2.13-3.9.2
node=node-v22.24.0-linux-x64
proxy="devicehive-ws-proxy-$proxy_revision"

mkdir -p "$work/dist/boot" "$work/source"
(
    cd "$work/source"
    if [[ -n $revision ]]; then
        git init --quiet
        git -c protocol.allow=never -c protocol.https.allow=always fetch --no-tags --depth=1 "$repository" "$revision"
        [[ $(git rev-parse FETCH_HEAD) == "$revision" ]]
        git checkout --quiet --detach FETCH_HEAD
    else
        tar --extract --file=- --no-same-owner --no-same-permissions
    fi
)

get_keyring() {
    local url=$1 fingerprint=$2 keyring=$3
    local key_source="$work/${keyring##*/}.asc"
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 15 --max-time 60 -o "$key_source" "$url"
    gpg --batch --import "$key_source"
    gpg --batch --export "$fingerprint" > "$keyring"
    [[ -s $keyring ]] || { printf 'Pinned release key unavailable: %s\n' "$fingerprint" >&2; exit 1; }
}

export GNUPGHOME="$work/gnupg" GIT_TERMINAL_PROMPT=0
mkdir -m 0700 "$GNUPGHOME"
get_keyring https://downloads.apache.org/kafka/KEYS "$kafka_fingerprint" "$work/kafka.gpg"
get_keyring "https://raw.githubusercontent.com/nodejs/release-keys/main/keys/$node_fingerprint.asc" "$node_fingerprint" "$work/node.gpg"
bash "$tools/stage-artifacts.sh" "$archives" "$work/kafka.gpg" "$work/node.gpg"
get_keyring https://downloads.apache.org/maven/KEYS "$maven_fingerprint" "$work/maven.gpg"
for artifact in "$maven_archive" "$maven_archive.asc"; do
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 15 --max-time 120 \
        -o "$work/$artifact" "${maven_url}${artifact#"$maven_archive"}"
done
printf '%s  %s\n' "$maven_sha" "$work/$maven_archive" | sha512sum --check
gpgv --keyring "$work/maven.gpg" "$work/$maven_archive.asc" "$work/$maven_archive"
tar --extract --file="$work/$maven_archive" --directory="$work" --no-same-owner --no-same-permissions
export PATH="$JAVA_HOME/bin:$work/apache-maven-3.9.11/bin:$PATH"

for archive in "$kafka.tgz" "$node.tar.xz" "$proxy.tar.gz"; do
    tar --extract --file="$archives/$archive" --directory="$work/dist" --no-same-owner --no-same-permissions
done
(
    cd "$work/dist/$proxy"
    git apply --check "$tools/ws-proxy-kafkajs-lock.patch"
    git apply "$tools/ws-proxy-kafkajs-lock.patch"
    export PATH="$work/dist/$node/bin:$PATH"
    npm ci --omit=dev --ignore-scripts --no-audit --no-fund --registry=https://registry.npmjs.org
)
(
    cd "$work/source"
    java -version
    mvn -version
    mvn -B -ntp clean package
    for service in backend auth frontend; do
        jars=("devicehive-$service"/target/*-boot.jar)
        [[ ${#jars[@]} == 1 && -f ${jars[0]} ]] || { printf 'Expected one %s Boot JAR.\n' "$service" >&2; exit 1; }
        install -m 0644 "${jars[0]}" "$work/dist/boot/$service.jar"
    done
    install -m 0644 devicehive-rdbms-dao/src/main/resources/redisson.yaml "$work/dist/boot/redisson.yaml"
)
