#!/usr/bin/env bash
set -euo pipefail
umask 077
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$script_dir/install-functions.sh"

repo=https://github.com/ragutom/devicehive-java-server.git
revision=1ef20c0fe656efe2e777fd8c05007e60b3e1fbc7
hostname=devicehive.lab
https_port=9443
api_prefix=/auth/devices
auth_prefix=/accounts/auth
validate_settings
[[ $source_kind == github ]]
if (repo=https://github.com.example.com/owner/repo; validate_settings) 2>/dev/null; then
    die 'Accepted a source URL outside GitHub.'
fi

mode=plan
[[ $(select_admin_console ask ask false </dev/null 2>/dev/null) == true ]]
[[ $(printf 'n\n' | select_admin_console ask ask false 2>/dev/null) == false ]]
[[ $(select_admin_console ask false false </dev/null) == false ]]
[[ $(select_admin_console true false false </dev/null) == true ]]
[[ $(select_admin_console ask ask true </dev/null) == true ]]
[[ $(select_admin_console false ask false </dev/null) == false ]]
if (select_admin_console false true true) 2>/dev/null; then die 'An installed Admin Console could be disabled accidentally.'; fi
if (printf 'maybe\n' | select_admin_console ask ask false) 2>/dev/null; then die 'Accepted an invalid Admin Console selection.'; fi

for invalid in 'hostname=bad;host' 'https_port=9092' 'https_port=99999' 'revision=main' 'api_prefix=/accounts/auth/api' 'api_prefix=/bad?query'; do
    if (declare "$invalid"; validate_settings) 2>/dev/null; then die "Accepted invalid setting: $invalid"; fi
done
(https_port=443; validate_settings)

fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
(
    repo="$fixture/local DeviceHive" revision= build="$fixture/build"
    mkdir -p "$build" "$repo"/{devicehive-auth,devicehive-backend,devicehive-frontend/target,.git}
    touch "$repo"/{pom.xml,devicehive-auth/pom.xml,devicehive-backend/pom.xml,devicehive-frontend/pom.xml}
    touch "$repo"/{.git/config,devicehive-frontend/target/old.jar}
    printf 'local edit\n' > "$repo/devicehive-frontend/pom.xml"
    validate_settings
    [[ $source_kind == local ]]
    snapshot_local_source "$build/local-source.tar"
    printf 'later edit\n' > "$repo/devicehive-frontend/pom.xml"
    snapshot_local_source "$build/local-source.tar"
    [[ $(tar -xOf "$build/local-source.tar" ./devicehive-frontend/pom.xml) == 'local edit' ]]
    entries=$(tar -tf "$build/local-source.tar")
    [[ $entries != *'/.git'* && $entries != *'/target'* ]]
)
config="$fixture/config" scratch="$fixture/scratch"
with_admin_console=false
mkdir "$config" "$scratch"
read_client_site </dev/null 2>/dev/null
[[ -z $client_site_port && ! -e $client_site_settings ]]
(
    ss() { [[ $* == '-H -ltn sport = :8444' ]]; }
    read_client_site <<< $'yes\ncustomer-ui\n' 2>/dev/null
    [[ $client_site_root == /var/www/devicehive-client/customer-ui && $client_site_port == 8444 ]]
)
(
    ss() { [[ $* == '-H -ltn sport = :443' ]]; }
    read_client_site <<< $'yes\ncustomer-ui\n443' 2>/dev/null
    [[ $client_site_port == 443 ]]
)
if (ss() { printf 'port in use\n'; }; read_client_site <<< $'yes\nclient\n8444') 2>/dev/null; then
    die 'Accepted an occupied client website port.'
fi
for invalid_folder in '../client' '/srv/client' 'a b' 'bad;root'; do
    if (client_site_folder=$invalid_folder client_site_port=8444; validate_client_site) 2>/dev/null; then
        die "Accepted an invalid client website folder: $invalid_folder"
    fi
done
for invalid_port in 9443 8080 8110 0 65536; do
    if (client_site_folder=client client_site_port=$invalid_port; validate_client_site) 2>/dev/null; then
        die "Accepted an invalid client website port: $invalid_port"
    fi
done
(client_site_folder=client client_site_port=80; validate_client_site)
configure_nginx
if grep -Fq 'listen 127.0.0.1:8444 ssl;' "$config/nginx.conf"; then die 'Enabled the client website by default.'; fi
grep -Fq 'listen 127.0.0.1:9443 ssl;' "$config/nginx.conf"
grep -Fq 'location = /auth/devices/websocket {' "$config/nginx.conf"
grep -Fq 'location /accounts/auth/rest/ {' "$config/nginx.conf"
grep -Fq 'proxy_pass http://127.0.0.1:8080;' "$config/nginx.conf"
[[ $(render_app_config frontend) == *'server.servlet.context-path=/auth/devices'*'auth.base.url=http://127.0.0.1:8090/accounts/auth/rest'* ]]
[[ $(render_app_config auth) == *'server.servlet.context-path=/accounts/auth'* ]]
[[ $(render_app_config common) == *'server.forward-headers-strategy=none'* ]]
grep -Fq 'ssl_certificate_key /run/credentials/devicehive-native-nginx.service/tls.key;' "$config/nginx.conf"
openssl verify -CAfile "$config/tls/localhost.crt" -verify_hostname "$hostname" "$config/tls/localhost.crt" >/dev/null
certificate=$(sha256sum "$config/tls/localhost.crt")
configure_nginx
[[ $(sha256sum "$config/tls/localhost.crt") == "$certificate" ]]
[[ $(stat -c %a "$config/tls/localhost.key") == 600 ]]

if grep -Fq 'location /admin/' "$config/nginx.conf"; then die 'Admin Console route was enabled after opting out.'; fi
with_admin_console=true
validate_admin_prefixes
if (api_prefix=/admin/api; validate_admin_prefixes) 2>/dev/null; then die 'An API prefix under /admin was accepted.'; fi
configure_nginx
grep -Fq 'location /admin/ {' "$config/nginx.conf"
grep -Fq 'try_files $uri $uri/ /admin/index.html;' "$config/nginx.conf"
grep -Fq 'include /etc/nginx/mime.types;' "$config/nginx.conf"
grep -Fq 'location = /auth/devices/websocket {' "$config/nginx.conf"
configure_nginx

client_site_port=443 client_site_root="$fixture/www/client"
configure_nginx
[[ -d $client_site_root ]]
grep -Fq 'listen 127.0.0.1:443 ssl;' "$config/nginx.conf"
grep -Fq 'listen 127.0.0.1:9443 ssl;' "$config/nginx.conf"
grep -Fq "root $client_site_root;" "$config/nginx.conf"
grep -Fq 'disable_symlinks on;' "$config/nginx.conf"
grep -Fq 'try_files $uri $uri/ =404;' "$config/nginx.conf"
grep -Fq 'location /admin/ {' "$config/nginx.conf"
printf '<h1>Client fixture</h1>\n' > "$client_site_root/index.html"
nginx_config=$(stat -c '%i:%y' "$config/nginx.conf")
configure_nginx
[[ $(stat -c '%i:%y' "$config/nginx.conf") == "$nginx_config" ]]
grep -Fq '<h1>Client fixture</h1>' "$client_site_root/index.html"

if grep -Fq 'listen 127.0.0.1:8082;' "$config/nginx.conf"; then die 'Enabled the device gateway by default.'; fi
read_legacy_device_ws <<< 'no' 2>/dev/null
[[ -z $legacy_device_bind && $frontend_port == 8080 ]]
ss() { [[ $* == '-H -ltn sport = :8082' ]]; }
device_ws=true
configure_nginx
grep -Fq 'listen 127.0.0.1:8082;' "$config/nginx.conf"
grep -Fq 'return 426;' "$config/nginx.conf"
grep -Fq 'listen 127.0.0.1:443 ssl;' "$config/nginx.conf"
grep -Fq 'location /admin/ {' "$config/nginx.conf"
configure_nginx

ss() { [[ $* == '-H -ltn sport = :8082' || $* == '-H -ltn sport = :8081' || $* == '-H -ltn sport = :8080' || $* == '-H -ltn sport = :18080' ]]; }
if (read_legacy_device_ws <<< $'yes\n0.0.0.0') 2>/dev/null; then
    die 'Accepted a wildcard legacy device address.'
fi
if (client_site_port=8081; read_legacy_device_ws <<< $'yes\n127.0.0.1') 2>/dev/null; then
    die 'Accepted a conflicting Java frontend port.'
fi
for invalid_port in 443 9443 8081 8082 0 65536; do
    if (read_legacy_device_ws <<< "$(printf 'yes\n127.0.0.1\n%s' "$invalid_port")") 2>/dev/null; then
        die "Accepted a reserved, conflicting, or invalid legacy device port: $invalid_port"
    fi
done
read_legacy_device_ws <<< $'yes\n127.0.0.1' 2>/dev/null
[[ $legacy_device_bind == 127.0.0.1 && $legacy_device_port == 8080 && $frontend_port == 8081 && $device_ws == true ]]
read_legacy_device_ws <<< $'yes\n127.0.0.1\n18080' 2>/dev/null
[[ $legacy_device_port == 18080 ]]
configure_nginx
[[ $(grep -Fc 'proxy_pass http://127.0.0.1:8081;' "$config/nginx.conf") == 4 ]]
grep -Fq 'proxy_set_header X-Forwarded-Port 18080;' "$config/nginx.conf"
[[ $(grep -Fc 'if ($http_host = "") { return 400; }' "$config/nginx.conf") == 2 ]]
grep -Fq 'listen 127.0.0.1:9443 ssl;' "$config/nginx.conf"
grep -Fq 'listen 127.0.0.1:443 ssl;' "$config/nginx.conf"
configure_nginx

printf '# local adjustment\n' >> "$config/nginx.conf"
if (configure_nginx) 2>/dev/null; then die 'An edited configuration was accepted.'; fi
grep -q '# local adjustment' "$config/nginx.conf"

printf 'old managed settings\n' > "$scratch/installed"
old_digest=$(sha256sum "$scratch/installed")
printf 'new managed settings\n' > "$scratch/updated"
install_once "$scratch/updated" "$scratch/installed" 0644 "${old_digest%% *}"
cmp -s "$scratch/updated" "$scratch/installed"
printf 'local adjustment\n' > "$scratch/installed"
if (install_once "$scratch/updated" "$scratch/installed" 0644 "${old_digest%% *}") 2>/dev/null; then
    die 'Overwrote a locally edited managed file.'
fi
cat > "$scratch/broker-cli" <<'BROKER'
#!/usr/bin/env bash
[[ $* == '--bootstrap-server 127.0.0.1:9092' ]] || exit 2
state=${0%/*}/attempts
attempt=0
if [[ -f $state ]]; then attempt=$(< "$state"); fi
printf '%s\n' "$((++attempt))" > "$state"
case "$attempt" in
    1) exit 1 ;;
    2) printf 'No broker metadata yet\n' ;;
    *) printf '127.0.0.1:9092 (id: 0 rack: null) -> (\n' ;;
esac
BROKER
chmod +x "$scratch/broker-cli"
bash "$script_dir/wait-for-kafka.sh" "$scratch/broker-cli"
[[ $(< "$scratch/attempts") == 3 ]]
printf 'Installer validation, TLS rendering, and rerun tests passed.\n'
