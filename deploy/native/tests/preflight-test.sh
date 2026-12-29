#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
preflight="$script_dir/../preflight.sh"
fixtures=$(mktemp -d)
trap 'rm -f -- "$fixtures"/*; rmdir -- "$fixtures"' EXIT

cat > "$fixtures/dpkg" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${TEST_ARCH:-amd64}"
EOF
cat > "$fixtures/ss" <<'EOF'
#!/usr/bin/env bash
if [[ ${TEST_OCCUPIED_PORT:-} == yes ]]; then
    printf 'LISTEN 0 511 [::]:3000 [::]:*\n'
fi
EOF
cat > "$fixtures/apt-cache" <<'EOF'
#!/usr/bin/env bash
if [[ ${TEST_MISSING_PACKAGE:-} == "$2" ]]; then
    printf '  Candidate: (none)\n'
else
    printf '  Candidate: 1.0\n'
fi
EOF
cat > "$fixtures/apt-get" <<'EOF'
#!/usr/bin/env bash
[[ $1 == --simulate && $2 == --no-install-recommends && $3 == install ]] || exit 99
printf 'APT simulation reached\n'
EOF
chmod +x "$fixtures/dpkg" "$fixtures/ss" "$fixtures/apt-cache" "$fixtures/apt-get"
export PATH="$fixtures:$PATH"

bash "$preflight" --help | grep -q '^Usage:'
plan=$(bash "$preflight" --plan)
[[ $plan == *'APT simulation reached'* ]]
[[ $(bash "$preflight" --plan) == "$plan" ]]

if result=$(TEST_ARCH=arm64 bash "$preflight" --plan 2>&1); then
    printf 'Expected unsupported architecture to fail\n' >&2
    exit 1
fi
[[ $result == *'amd64 is the initial test architecture'* && $result != *'APT simulation reached'* ]]

if result=$(TEST_OCCUPIED_PORT=yes bash "$preflight" --plan 2>&1); then
    printf 'Expected occupied port to fail\n' >&2
    exit 1
fi
[[ $result == *'installation: 3000'* && $result != *'APT simulation reached'* ]]

if result=$(TEST_MISSING_PACKAGE=nginx bash "$preflight" --plan 2>&1); then
    printf 'Expected missing package candidate to fail\n' >&2
    exit 1
fi
[[ $result == *'package candidates are unavailable'* && $result != *'APT simulation reached'* ]]
printf 'Preflight tests passed.\n'
