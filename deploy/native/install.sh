#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export LC_ALL=C
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$script_dir/native-packages.sh"
source "$script_dir/install-functions.sh"

config=/etc/devicehive-native
prefix=/opt/devicehive-native
build=/var/lib/devicehive-native-build
pgdata=/var/lib/devicehive-native-postgresql
settings="$config/install.conf"
default_repo=https://github.com/ragutom/devicehive-java-server.git
repo=$default_repo
default_revision=1ef20c0fe656efe2e777fd8c05007e60b3e1fbc7
build_user=dh-native-build
java_home=/usr/lib/jvm/java-17-openjdk-amd64
pgbin=/usr/lib/postgresql/16/bin
vendor_units=(postgresql.service postgresql@.service redis-server.service nginx.service)
core_units=(devicehive-native-postgresql devicehive-native-redis devicehive-native-zookeeper devicehive-native-kafka devicehive-native-ws-proxy)
app_units=(devicehive-native-java@backend devicehive-native-java@auth devicehive-native-java@frontend devicehive-native-nginx)

mode=apply
admin_request=ask
device_ws=false
for option in "$@"; do
    case "$option" in
        --plan) mode=plan ;;
        --with-admin-console)
            [[ $admin_request != false ]] || die 'Choose only one Admin Console option.'
            admin_request=true ;;
        --without-admin-console)
            [[ $admin_request != true ]] || die 'Choose only one Admin Console option.'
            admin_request=false ;;
        --with-device-ws) device_ws=true ;;
        --help|-h) printf 'Usage: [sudo] bash %s [--plan] [--with-admin-console|--without-admin-console] [--with-device-ws]\n' "${0##*/}"; exit 0 ;;
        *) die 'Use --help for usage.' ;;
    esac
done

check_host
if [[ $mode == apply ]]; then
    (( EUID == 0 )) || die 'Apply on the disposable VM with sudo. Use --plan for a read-only preview.'
    exec 9>/run/lock/devicehive-native-install.lock
    flock -n 9 || die 'Another DeviceHive installer is running.'
fi

resume=false
if [[ -f $settings && ! -L $settings && $(stat -c '%u:%a' "$settings") == '0:644' ]]; then
    mapfile -t saved < "$settings"
    case "${saved[0]:-}:${#saved[@]}" in
        devicehive-native-v1:6) ;;
        devicehive-native-v2:7) repo=${saved[6]} ;;
        *) die 'Unrecognized installer settings.' ;;
    esac
    revision=${saved[1]} hostname=${saved[2]} https_port=${saved[3]} api_prefix=${saved[4]} auth_prefix=${saved[5]}
    resume=true
else
    [[ ! -e $config && ! -L $config ]] || die 'Existing DeviceHive configuration is outside this installer’s ownership.'
    read_choice repo 'DeviceHive source (GitHub HTTPS URL or local folder)' "$default_repo"
    classify_source
    if [[ $source_kind == github ]]; then
        commit_default=
        if [[ ${repo%.git} == "${default_repo%.git}" ]]; then commit_default=$default_revision; fi
        read_choice revision 'DeviceHive source commit (full SHA)' "$commit_default"
    else
        revision=
        repo=$(realpath -e -- "$repo") || die 'The local DeviceHive folder does not exist.'
    fi
    read_choice hostname 'HTTPS certificate hostname' localhost
    read_choice https_port 'DeviceHive API and Admin Console loopback HTTPS port' 8443
    read_choice api_prefix 'Device API base path' /api
    read_choice auth_prefix 'Authentication API base path' /auth
fi
validate_settings
if [[ $source_kind == local && ! -f $config/build.ready && ! -f $build/local-source.tar ]]; then
    check_local_source
fi
admin_preference="$config/admin-console.preference"
saved_admin=ask
if [[ -e $admin_preference || -L $admin_preference ]]; then
    [[ -f $admin_preference && ! -L $admin_preference && $(stat -c '%u:%a' "$admin_preference") == '0:644' ]] \
        || die 'The saved Admin Console preference is not a managed file.'
    saved_admin=$(< "$admin_preference")
    [[ $saved_admin == true || $saved_admin == false ]] || die 'The saved Admin Console preference is invalid.'
fi
admin_installed=false
if [[ -f $config/admin-console.ready ]]; then admin_installed=true; fi
with_admin_console=$(select_admin_console "$admin_request" "$saved_admin" "$admin_installed")
if $with_admin_console; then validate_admin_prefixes; fi
read_client_site
if [[ -f $config/device-ws.enabled ]]; then device_ws=true; fi
read_legacy_device_ws
if $device_ws; then
    [[ $https_port != 8082 && $client_site_port != 8082 ]] || die 'The device WebSocket gateway needs loopback port 8082.'
fi
if ! $resume; then
    check_fresh_target
fi

printf '\nDeviceHive loopback installation on Ubuntu 24.04 amd64\n'
if [[ $source_kind == github ]]; then
    printf 'Source: %s at %s\n' "$repo" "$revision"
else
    printf 'Source: local folder %s\n' "$repo"
fi
printf 'HTTPS: https://%s:%s\nREST: %s/rest\nWebSocket: %s/websocket\nAuth: %s/rest\n' \
    "$hostname" "$https_port" "$api_prefix" "$api_prefix" "$auth_prefix"
printf 'APT packages: %s\n' "${packages[*]}"
printf 'Plan: verify Kafka and Node releases, build DeviceHive with Maven, generate credentials, and start the private systemd services.\n'
if $resume; then
    printf 'This run uses the saved configuration and preserves the managed data and credentials.\n'
fi
if $with_admin_console; then
    printf 'Admin Console: https://%s:%s/admin/ (loopback)\n' "$hostname" "$https_port"
else
    printf 'Admin Console: skipped\n'
fi
if [[ -n $client_site_port ]]; then
    printf 'Client website: https://%s:%s/ (loopback), files in %s\n' "$hostname" "$client_site_port" "$client_site_root"
else
    printf 'Client website: skipped\n'
fi
if $device_ws; then
    printf 'Device WebSocket gateway: ws://127.0.0.1:8082%s/websocket (loopback)\n' "$api_prefix"
fi
if [[ -n $legacy_device_bind ]]; then
    printf 'Legacy device WebSocket: ws://%s:%s%s/websocket (missing Host only)\n' "$legacy_device_bind" "$legacy_device_port" "$api_prefix"
fi
[[ $mode == apply ]] || exit 0
printf '\nType INSTALL to apply this plan on the disposable VM: ' >&2
IFS= read -r approval || die 'Installation was cancelled.'
[[ $approval == INSTALL ]] || die 'Installation was cancelled.'

stage=initialization
scratch=$(mktemp -d /run/devicehive-native.XXXXXXXX)
policy=/usr/sbin/policy-rc.d
policy_active=false
cleanup() {
    if $policy_active && cmp -s "$scratch/policy-rc.d" "$policy"; then rm -f -- "$policy"; fi
    rm -f -- "$scratch"/*
    rmdir -- "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'printf "Installation failed during %s (line %s). Correct the cause and rerun the same command.\n" "$stage" "$LINENO" >&2' ERR

if ! $resume; then
    install -d -m 0755 "$config"
    printf '%s\n' devicehive-native-v2 "$revision" "$hostname" "$https_port" "$api_prefix" "$auth_prefix" "$repo" > "$scratch/install.conf"
    install -m 0644 "$scratch/install.conf" "$settings"
fi
if [[ $saved_admin != "$with_admin_console" ]]; then
    preference_pending=$(mktemp "$config/.admin-console.XXXXXXXX")
    printf '%s\n' "$with_admin_console" > "$preference_pending"
    chmod 0644 "$preference_pending"
    mv -T -- "$preference_pending" "$admin_preference"
fi
if [[ -n $client_site_port && ! -e $client_site_settings ]]; then
    site_pending=$(mktemp "$config/.client-site.XXXXXXXX")
    printf '%s\n' "$client_site_folder" "$client_site_port" > "$site_pending"
    chmod 0644 "$site_pending"
    mv -T -- "$site_pending" "$client_site_settings"
fi
if $device_ws; then touch "$config/device-ws.enabled"; fi
if [[ -n $legacy_device_bind ]]; then
    {
        printf '%s\n' "$legacy_device_bind"
        if [[ $legacy_device_port != 8080 ]]; then printf '%s\n' "$legacy_device_port"; fi
    } > "$scratch/legacy-device-ws.address"
    install_once "$scratch/legacy-device-ws.address" "$config/legacy-device-ws.address" 0644
fi

stage='Ubuntu package installation'
install_packages
stage='artifact verification and Java build'
prepare_artifacts
if $with_admin_console; then
    stage='Admin Console build'
    prepare_admin_console
fi
stage='private configuration'
configure_services
stage='PostgreSQL initialization and infrastructure readiness'
start_infrastructure
stage='DeviceHive startup and TLS verification'
start_devicehive

printf '\nReady on https://%s:%s%s/rest/info (loopback).\n' "$hostname" "$https_port" "$api_prefix"
printf 'Initial dhadmin password: sudo cat %s/admin-password\n' "$config"
printf 'Local TLS certificate: %s/tls/localhost.crt\n' "$config"
if $with_admin_console; then
    printf 'Admin Console: https://%s:%s/admin/\n' "$hostname" "$https_port"
fi
if [[ -n $client_site_port ]]; then
    printf 'Client website: https://%s:%s/\nPublish the static site files in %s\n' \
        "$hostname" "$client_site_port" "$client_site_root"
fi
if $device_ws; then
    printf 'Device WebSocket gateway: ws://127.0.0.1:8082%s/websocket\n' "$api_prefix"
fi
if [[ -n $legacy_device_bind ]]; then
    printf 'Legacy device WebSocket: ws://%s:%s%s/websocket\n' "$legacy_device_bind" "$legacy_device_port" "$api_prefix"
fi
