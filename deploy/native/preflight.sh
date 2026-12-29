#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

usage() {
    printf 'Usage: bash %s [--plan]\n' "${0##*/}"
    printf 'Check a fresh Ubuntu 24.04 amd64 target. --plan also simulates APT installation.\n'
}

fail() {
    printf 'Preflight failed: %s\n' "$1" >&2
    exit 1
}

case "${1:-}" in
    '') simulate=false ;;
    --plan) simulate=true ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac
(( $# <= 1 )) || { usage >&2; exit 2; }

[[ $(uname -s) == Linux && -r /etc/os-release ]] || fail 'Ubuntu 24.04 LTS is required.'
# shellcheck source=/etc/os-release
. /etc/os-release
[[ ${ID:-} == ubuntu && ${VERSION_ID:-} == 24.04 ]] || fail 'Ubuntu 24.04 LTS is required.'

for command in dpkg dpkg-query apt-cache apt-get ss systemd-detect-virt; do
    command -v "$command" >/dev/null || fail "Required host tool is missing: $command"
done

[[ $(uname -m) == x86_64 && $(dpkg --print-architecture) == amd64 ]] || fail 'amd64 is the initial test architecture.'
[[ $(< /proc/1/comm) == systemd ]] || fail 'systemd must be running as PID 1.'
virtualization=$(systemd-detect-virt || true)
printf 'Host: Ubuntu %s amd64 (%s)\n' "$VERSION_ID" "${virtualization:-unknown virtualization}"
if [[ $virtualization == wsl ]]; then
    printf 'WSL can check the plan. Clean-install acceptance requires a disposable Ubuntu Server VM.\n'
fi

packages=(openjdk-17-jdk-headless postgresql-16 postgresql-client-16 redis-server redis-tools nginx ca-certificates curl gpgv git xz-utils)
missing=0
printf '\n%-28s %-28s %s\n' Package Installed 'APT candidate'
for package in "${packages[@]}"; do
    policy=$(apt-cache policy "$package") || fail "Could not read APT metadata for $package."
    candidate=$(awk '$1 == "Candidate:" {print $2; exit}' <<< "$policy")
    installed=$(dpkg-query -W -f='${db:Status-Status} ${Version}\n' "$package" 2>/dev/null || true)
    if [[ $installed == 'installed '* ]]; then
        installed=${installed#installed }
    else
        installed='(none)'
    fi
    printf '%-28s %-28s %s\n' "$package" "$installed" "${candidate:-(none)}"
    if [[ -z $candidate || $candidate == '(none)' ]]; then
        missing=1
    fi
done

listeners=$(ss -H -ltn) || fail 'Could not inspect local TCP listeners.'
ports=$(awk '{n = split($4, address, ":"); p = address[n]; if (p ~ /^(80|443|2181|3000|5432|6379|8000|8080|8090|8443|9092)$/) print p}' <<< "$listeners" | sort -nu)
if [[ -n $ports ]]; then
    printf '\nOccupied TCP ports relevant to a fresh installation: %s\n' "$(paste -sd, <<< "$ports")" >&2
    fail 'Inspect the existing listeners before installing. No service was changed.'
fi
(( missing == 0 )) || fail 'One or more Ubuntu package candidates are unavailable. Check the signed Noble repositories and refresh package indexes separately.'

if $simulate; then
    printf '\nAPT simulation using the current package indexes\n'
    apt-get --simulate --no-install-recommends install "${packages[@]}"
fi
printf '\nRead-only package and listener checks passed. Runtime compatibility requires separate verification.\n'
