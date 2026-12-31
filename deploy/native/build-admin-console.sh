#!/usr/bin/env bash
set -euo pipefail
umask 022

(( EUID != 0 && $# == 4 )) || { printf 'Run the Admin Console build with the unprivileged build account.\n' >&2; exit 2; }
tools=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=$1 node_root=$2 api_prefix=$3 auth_prefix=$4
[[ $api_prefix =~ ^(/[a-zA-Z0-9_-]+)+$ && $auth_prefix =~ ^(/[a-zA-Z0-9_-]+)+$ ]]
export PATH="$node_root/bin:$PATH"
export npm_config_userconfig="$work/npmrc"

revision=c5018726380391dd0c7c04f0de7c86e369ef9c23
digest=31f490fd0660c66a3b45c889cbb9b5e9328bb5cb53d0aa63c2c6f9ae5bdfbc23
archive="$work/devicehive-admin-panel.tar.gz"
curl --fail --silent --show-error --location --retry 2 --connect-timeout 15 --max-time 120 \
    --proto '=https' --proto-redir '=https' --output "$archive" \
    "https://codeload.github.com/devicehive/devicehive-admin-panel/tar.gz/$revision"
printf '%s  %s\n' "$digest" "$archive" | sha256sum --check
tar --extract --file="$archive" --directory="$work" --no-same-owner --no-same-permissions

mkdir "$work/sass"
cp "$tools"/admin-sass/package*.json "$work/sass/"
npm --prefix "$work/sass" ci --ignore-scripts --no-audit --no-fund --registry=https://registry.npmjs.org

cd "$work/devicehive-admin-panel-$revision"
npm ci --legacy-peer-deps --ignore-scripts --no-audit --no-fund --registry=https://registry.npmjs.org
# Preserve the Sass loader's render API without running the archived native Node Sass addon.
export DEVICEHIVE_DART_SASS="$work/sass/node_modules/sass"
printf '%s\n' 'module.exports = require(process.env.DEVICEHIVE_DART_SASS);' > node_modules/node-sass/lib/index.js

sed -i \
    -e "s|http://playground-dev.devicehive.com/api/rest|$api_prefix/rest|" \
    -e "s|http://playground-dev.devicehive.com/auth/rest|$auth_prefix/rest|" \
    -e 's|http://playground-dev.devicehive.com/plugin/rest|/plugin/rest|' src/environments/environment.prod.ts
if grep -q 'playground-dev.devicehive.com' src/environments/environment.prod.ts; then
    printf 'Admin Console endpoint configuration was incomplete.\n' >&2
    exit 1
fi

# This deployment uses DeviceHive logins and does not include OAuth or plugin management.
sed -i '\|https://apis.google.com/js/platform.js|d; \|https://connect.facebook.net/en_US/sdk.js|d' src/index.html
sed -i '/id="menu.plugins"/d' src/app/admin/admin.component.html
sed -i "/hopscotch.startTour(tour);/i\    tour.steps = tour.steps.filter(step => step.target !== 'menu.plugins');" src/app/core/app-tour.service.ts
npm run build -- --base-href /admin/
grep -Fq '<base href="/admin/">' dist/index.html

mkdir "$work/admin-www"
mv dist "$work/admin-www/admin"
install -m 0644 LICENSE "$work/admin-www/admin/LICENSE"
