#!/usr/bin/env bash
set -euo pipefail
umask 077

usage() {
    printf 'Usage: bash %s DIRECTORY KAFKA_KEYRING NODE_KEYRING\n' "${0##*/}"
    printf 'Download and verify the pinned amd64 staging archives without extracting or installing them.\n'
}

fail() {
    printf 'Artifact staging failed: %s\n' "$1" >&2
    exit 1
}

if [[ ${1:-} == --help ]]; then
    usage
    exit 0
fi
(( $# == 3 )) || { usage >&2; exit 2; }
(( EUID != 0 )) || fail 'Run this stage as an unprivileged user.'
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || fail 'The pinned archives target Linux amd64.'

destination=$(realpath -e -- "$1") || fail 'Create a private staging directory first.'
kafka_keyring=$(realpath -e -- "$2") || fail 'Supply the trusted Apache Kafka release keyring.'
node_keyring=$(realpath -e -- "$3") || fail 'Supply the trusted Node.js release keyring.'
[[ -d $destination && -O $destination ]] || fail 'The staging directory must be owned by this user.'
[[ -f $kafka_keyring && -r $kafka_keyring && -f $node_keyring && -r $node_keyring ]] || fail 'Both trusted keyrings must be readable files.'

kafka_archive=kafka_2.13-3.9.2.tgz
kafka_url="https://archive.apache.org/dist/kafka/3.9.2/$kafka_archive"
kafka_sha=01186a5086b5ae753811ee71808a797baec1303d4e0d4b1c0acf42c489654a7b8988136f8469d0b66f0be439f8e3e9b816171ea0b0d7a36462b07aa2d3ef0023
node_archive=node-v22.24.0-linux-x64.tar.xz
node_url=https://nodejs.org/dist/v22.24.0
node_sha=d97f6cf3dcda8aac8401ffc168b0e6b6debb387a10816752e40e4bc88de33fa2
proxy_revision=ded0f895dc4702838b0be6d4d6024350ae70b1ca
proxy_archive="devicehive-ws-proxy-$proxy_revision.tar.gz"
proxy_url="https://codeload.github.com/devicehive/devicehive-ws-proxy/tar.gz/$proxy_revision"
proxy_sha=798b37e5d593671ea895f9f4a8ff41ae453aec7c301004a3eccb71ca55ad274a

temporary=$(mktemp -d "$destination/.devicehive-download.XXXXXXXX")
trap 'rm -f -- "$temporary"/*; rmdir -- "$temporary"' EXIT

download() {
    curl --fail --silent --show-error --location --retry 2 --connect-timeout 15 --max-time 300 \
        --proto '=https' --proto-redir '=https' --output "$temporary/$2" "$1"
}

verify_digest() {
    local digest
    digest=$("$2" < "$1") || fail "Could not hash ${1##*/}."
    [[ ${digest%% *} == "$3" ]] || fail "Checksum mismatch for ${1##*/}."
}

already_staged() {
    local path="$destination/$1"
    [[ ! -L $path ]] || fail "Refusing to reuse a symbolic link at $1."
    [[ -e $path ]] || return 1
    [[ -f $path ]] || fail "Refusing to replace the existing path $1."
    verify_digest "$path" "$2" "$3"
    printf 'Verified existing %s\n' "$1"
}

publish() {
    ln --no-target-directory -- "$temporary/$1" "$destination/$1" || fail "Could not publish $1 without overwriting an existing path."
    printf 'Staged %s\n' "$1"
}

if ! already_staged "$kafka_archive" sha512sum "$kafka_sha"; then
    download "$kafka_url" "$kafka_archive"
    verify_digest "$temporary/$kafka_archive" sha512sum "$kafka_sha"
    download "$kafka_url.asc" "$kafka_archive.asc"
    gpgv --keyring "$kafka_keyring" "$temporary/$kafka_archive.asc" "$temporary/$kafka_archive"
    publish "$kafka_archive"
fi

if ! already_staged "$node_archive" sha256sum "$node_sha"; then
    download "$node_url/SHASUMS256.txt" SHASUMS256.txt
    download "$node_url/SHASUMS256.txt.sig" SHASUMS256.txt.sig
    gpgv --keyring "$node_keyring" "$temporary/SHASUMS256.txt.sig" "$temporary/SHASUMS256.txt"
    signed_sha=$(awk -v archive="$node_archive" '$2 == archive {print $1}' "$temporary/SHASUMS256.txt")
    [[ $signed_sha == "$node_sha" ]] || fail 'The signed Node.js manifest disagrees with the pinned checksum.'
    download "$node_url/$node_archive" "$node_archive"
    verify_digest "$temporary/$node_archive" sha256sum "$node_sha"
    publish "$node_archive"
fi

if ! already_staged "$proxy_archive" sha256sum "$proxy_sha"; then
    download "$proxy_url" "$proxy_archive"
    verify_digest "$temporary/$proxy_archive" sha256sum "$proxy_sha"
    publish "$proxy_archive"
fi
