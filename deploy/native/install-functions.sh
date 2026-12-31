die() { printf 'DeviceHive installer: %s\n' "$1" >&2; exit 1; }

check_host() {
    [[ $(uname -s) == Linux && -r /etc/os-release ]] || die 'Ubuntu Server 24.04 LTS amd64 is required.'
    source /etc/os-release
    [[ ${ID:-} == ubuntu && ${VERSION_ID:-} == 24.04 && $(dpkg --print-architecture) == amd64 &&
        $(uname -m) == x86_64 && $(< /proc/1/comm) == systemd ]] || die 'Ubuntu 24.04 amd64 with systemd is required.'
}

read_choice() {
    local answer
    printf '%s [%s]: ' "$2" "$3" >&2
    IFS= read -r answer || [[ $mode == plan ]] || die 'Installation was cancelled.'
    printf -v "$1" '%s' "${answer:-$3}"
}

classify_source() {
    [[ -n $repo && $repo != *$'\r'* && $repo != *$'\n'* ]] || die 'Enter a GitHub HTTPS repository URL or a local folder.'
    if [[ $repo =~ ^https://github[.]com/[a-zA-Z0-9][a-zA-Z0-9-]*/[a-zA-Z0-9_][a-zA-Z0-9_.-]*$ ]]; then
        source_kind=github
    else
        [[ $repo != *://* ]] || die 'Use a GitHub HTTPS repository URL or a local folder.'
        source_kind=local
    fi
}

validate_ingress_port() {
    local port=$1 label=$2
    [[ $port =~ ^[1-9][0-9]{0,4}$ ]] && (( port <= 65535 )) \
        || die "$label needs a TCP port between 1 and 65535."
    case "$port" in
        2181|3000|3001|5432|6379|8000|8090|8110|9092) die "$label conflicts with a DeviceHive service on port $port." ;;
    esac
}

validate_settings() {
    classify_source
    if [[ $source_kind == github ]]; then
        [[ $revision =~ ^[0-9a-f]{40}$ ]] || die 'Enter a full, lowercase commit SHA from the selected repository.'
    else
        [[ $repo == /* && -z $revision ]] || die 'Invalid local DeviceHive source settings.'
    fi
    [[ ${#hostname} -le 253 && $hostname =~ ^[a-zA-Z]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)*$ ]] \
        || die 'Enter a DNS hostname such as localhost or devicehive.lab.'
    validate_ingress_port "$https_port" 'DeviceHive HTTPS'
    [[ $https_port != 8080 ]] || die 'DeviceHive HTTPS cannot use the reserved device port 8080.'
    [[ $api_prefix =~ ^(/[a-zA-Z0-9_-]+)+$ && $auth_prefix =~ ^(/[a-zA-Z0-9_-]+)+$ &&
        $api_prefix != "$auth_prefix" && $api_prefix != "$auth_prefix/"* && $auth_prefix != "$api_prefix/"* ]] \
        || die 'Choose two distinct, non-overlapping URL prefixes without a trailing slash.'
}

validate_admin_prefixes() {
    local path
    for path in "$api_prefix" "$auth_prefix"; do
        [[ $path != /admin && $path != /admin/* ]] || die 'The Admin Console reserves /admin/.'
    done
}

select_admin_console() {
    local requested=$1 saved=$2 installed=$3 answer
    if [[ $installed == true ]]; then
        [[ $requested != false ]] || die 'The Admin Console is already installed. A rerun preserves it.'
        printf 'true\n'
    elif [[ $requested != ask ]]; then
        printf '%s\n' "$requested"
    elif [[ $saved != ask ]]; then
        printf '%s\n' "$saved"
    else
        printf 'Install the Admin Console? [Y/n]: ' >&2
        IFS= read -r answer || [[ $mode == plan ]] || die 'Installation was cancelled.'
        case "${answer,,}" in
            ''|y|yes) printf 'true\n' ;;
            n|no) printf 'false\n' ;;
            *) die 'Enter yes or no for the Admin Console.' ;;
        esac
    fi
}

validate_client_site() {
    [[ $client_site_folder =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]{0,62}$ ]] \
        || die 'Use a single website folder name with letters, numbers, hyphens or underscores.'
    validate_ingress_port "$client_site_port" 'The client website'
    [[ $client_site_port != "$https_port" ]] || die 'The client website needs a different port from DeviceHive HTTPS.'
    [[ $client_site_port != 8080 ]] || die 'The client website cannot use the reserved device port 8080.'
}

read_client_site() {
    local choice default_port=8444 listeners
    local -a site_settings
    client_site_settings="$config/client-site.conf"
    client_site_port=
    if [[ -e $client_site_settings || -L $client_site_settings ]]; then
        [[ -f $client_site_settings && ! -L $client_site_settings &&
            $(stat -c '%u:%a' "$client_site_settings") == '0:644' ]] || die 'The saved client website settings are not a managed file.'
        mapfile -t site_settings < "$client_site_settings"
        [[ ${#site_settings[@]} == 2 ]] || die 'The saved client website settings are invalid.'
        client_site_folder=${site_settings[0]} client_site_port=${site_settings[1]}
        validate_client_site
    else
        read_choice choice 'Enable a static client website?' no
        case "${choice,,}" in
            n|no) return 0 ;;
            y|yes) ;;
            *) die 'Enter yes or no for the client website.' ;;
        esac
        if [[ $https_port == "$default_port" ]]; then default_port=8445; fi
        read_choice client_site_folder 'Client website folder name' client
        read_choice client_site_port 'Client website loopback HTTPS port' "$default_port"
        validate_client_site
        listeners=$(ss -H -ltn "sport = :$client_site_port") || die 'Could not inspect the client website port.'
        [[ -z $listeners ]] || die "TCP port $client_site_port is already in use. Choose another client website port."
    fi
    client_site_root="/var/www/devicehive-client/$client_site_folder"
}

read_legacy_device_ws() {
    local choice listeners configured_address="$config/legacy-device-ws.address"
    local -a settings
    legacy_device_bind=
    legacy_device_port=8080
    frontend_port=8080
    if [[ -e $configured_address || -L $configured_address ]]; then
        [[ -f $configured_address && ! -L $configured_address &&
            $(stat -c '%u:%a' "$configured_address") == '0:644' ]] || die 'The legacy device listener address is not a managed file.'
        mapfile -t settings < "$configured_address"
        [[ ${#settings[@]} == 1 || ${#settings[@]} == 2 ]] || die 'Invalid saved legacy device listener settings.'
        legacy_device_bind=${settings[0]}
        legacy_device_port=${settings[1]-8080}
    else
        read_choice choice 'Enable legacy devices without a Host header?' no
        case "${choice,,}" in
            n|no) return 0 ;;
            y|yes) ;;
            *) die 'Enter yes or no for legacy device WebSockets.' ;;
        esac
        read_choice legacy_device_bind 'Legacy device listen IPv4 address (use a LAN address for native access)' 127.0.0.1
        read_choice legacy_device_port 'Legacy device WebSocket port' 8080
    fi
    [[ $legacy_device_bind =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] &&
        ip -o -4 address show | awk -v wanted="$legacy_device_bind" '
            {split($4, address, "/"); if (address[1] == wanted) found=1} END {exit !found}
        ' || die 'Choose one IPv4 address assigned to this Linux host.'
    validate_ingress_port "$legacy_device_port" 'The legacy device listener'
    [[ $legacy_device_port != "$https_port" && $legacy_device_port != "$client_site_port" ]] \
        || die 'The legacy device listener needs a different port from the HTTPS listeners.'
    [[ $legacy_device_port != 8081 && $legacy_device_port != 8082 ]] \
        || die 'The legacy device listener cannot use internal ports 8081 or 8082.'
    [[ $https_port != 8081 && $client_site_port != 8081 ]] || die 'Legacy devices need loopback port 8081 for the Java frontend.'
    frontend_port=8081
    if [[ ! -f /etc/systemd/system/devicehive-native-java@frontend.service.d/legacy-port.conf ]] ||
        ! private_frontend_ready; then
        listeners=$(ss -H -ltn 'sport = :8081') || die 'Could not inspect the legacy frontend port.'
        [[ -z $listeners ]] || die 'TCP port 8081 is already in use.'
    fi
    if [[ ! -f $configured_address ]]; then
        listeners=$(ss -H -ltn "sport = :$legacy_device_port" | awk -v port="$legacy_device_port" -v bind="$legacy_device_bind" '
            $4 == "0.0.0.0:" port || $4 == "*:" port || $4 == "[::]:" port ||
            ($4 == bind ":" port && (bind != "127.0.0.1" || port != 8080)) { print $4 }
        ') || die 'Could not inspect the legacy device listener port.'
        [[ -z $listeners ]] || die "TCP port $legacy_device_port is already in use on the selected device address."
    fi
    device_ws=true
}

check_fresh_target() {
    local listeners port path
    local -a ports=(2181 3000 5432 6379 8000 "${frontend_port:-8080}" 8090 9092 "$https_port")
    if [[ -n $client_site_port ]]; then ports+=("$client_site_port"); fi
    if $device_ws; then ports+=(8082); fi
    if [[ -n $legacy_device_bind ]]; then ports+=("$legacy_device_port"); fi
    listeners=$(ss -H -ltn) || die 'Could not inspect TCP listeners.'
    for port in "${ports[@]}"; do
        if awk -v port="$port" '$4 ~ (":" port "$") { found=1 } END { exit !found }' <<< "$listeners"; then
            die "TCP port $port is already in use on this fresh-install target."
        fi
    done
    for path in "$prefix" "$pgdata" "$build" /var/lib/devicehive-native-kafka /var/lib/devicehive-native-zookeeper \
        /var/lib/devicehive-native-redis /var/lib/postgresql/16 /var/lib/redis/dump.rdb /var/lib/redis/appendonlydir; do
        [[ ! -e $path && ! -L $path ]] || die "Existing data or installation path: $path. Use a fresh VM."
    done
    if getent passwd "$build_user" >/dev/null; then die "Build account $build_user already exists."; fi
}

# The package daemons are masked so their default listeners cannot replace the private units.
install_packages() {
    local unit
    [[ ! -e $config/packages.ready ]] || return 0
    for unit in "${vendor_units[@]}"; do
        if systemctl is-active --quiet "$unit"; then die "Existing distribution service is active: $unit"; fi
    done
    printf '#!/bin/sh\n# DeviceHive native installer\nexit 101\n' > "$scratch/policy-rc.d"
    chmod 0755 "$scratch/policy-rc.d"
    if [[ -e $policy || -L $policy ]]; then
        cmp -s "$scratch/policy-rc.d" "$policy" && [[ ! -L $policy ]] || die 'A different package service policy already exists.'
    else
        (set -o noclobber; cat "$scratch/policy-rc.d" > "$policy") || die 'Could not reserve the package service policy.'
    fi
    policy_active=true
    chmod 0755 "$policy"
    systemctl mask "${vendor_units[@]}"
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get --yes --no-remove --no-install-recommends install "${packages[@]}"
    cmp -s "$scratch/policy-rc.d" "$policy" || die 'The package service policy changed during installation.'
    rm -f -- "$policy"
    policy_active=false
    touch "$config/packages.ready"
}

as_builder() {
    runuser -u "$build_user" -- env -i HOME="$build/home" PATH=/usr/bin:/bin JAVA_HOME="$java_home" LC_ALL=C "$@"
}

as_source_owner() {
    if (( EUID == 0 )) && [[ ${SUDO_UID:-0} != 0 && -n ${SUDO_USER:-} ]]; then
        runuser -u "$SUDO_USER" -- "$@"
    else
        "$@"
    fi
}

check_local_source() {
    local pom
    for pom in pom.xml devicehive-backend/pom.xml devicehive-auth/pom.xml devicehive-frontend/pom.xml; do
        as_source_owner test -f "$repo/$pom" && as_source_owner test -r "$repo/$pom" \
            || die "The local DeviceHive folder is missing a readable $pom."
    done
}

snapshot_local_source() {
    local archive=$1 pending
    if [[ -f $archive && ! -L $archive ]]; then return 0; fi
    [[ ! -e $archive && ! -L $archive ]] || die 'The local source snapshot is not a managed file.'
    check_local_source
    pending=$(mktemp "$build/.local-source.XXXXXXXX")
    if ! as_source_owner env -u TAR_OPTIONS tar --create --file=- --directory="$repo" \
        --exclude=.git --exclude=target . > "$pending"; then
        rm -f -- "$pending"
        die 'Could not snapshot the local DeviceHive source folder.'
    fi
    mv -T -- "$pending" "$archive"
}

publish_tree() {
    local source=$1 target=$2 pending
    [[ ! -e $target && ! -L $target ]] || return 0
    pending=$(mktemp -d "$prefix/.publish.XXXXXXXX")
    cp -R -P --preserve=mode --no-preserve=ownership -- "$source/." "$pending"
    chmod 0755 "$pending"
    mv -T -- "$pending" "$target"
}

prepare_artifacts() {
    local work tool build_input=/dev/null
    [[ ! -e $config/build.ready ]] || return 0
    if ! getent passwd "$build_user" >/dev/null; then
        useradd --system --user-group --home-dir "$build/home" --shell /usr/sbin/nologin "$build_user"
    fi
    install -d -m 0755 "$build" "$build/tools" "$prefix"
    install -d -m 0700 -o "$build_user" -g "$build_user" "$build/home" "$build/archives"
    install -m 0644 "$script_dir/stage-artifacts.sh" "$script_dir/build-native.sh" \
        "$script_dir/patches/ws-proxy-kafkajs-lock.patch" "$build/tools/"
    work=$(mktemp -d "$build/work.XXXXXXXX")
    chown "$build_user:$build_user" "$work"
    printf 'Building DeviceHive. Please wait while the installer prepares artifacts and packages the Java services.\n'
    printf 'Build log: %s/build.log\n' "$work"
    if [[ $source_kind == local ]]; then
        build_input="$build/local-source.tar"
        snapshot_local_source "$build_input"
    fi
    if ! as_builder bash "$build/tools/build-native.sh" "$work" "$build/archives" "$repo" "$revision" \
        < "$build_input" > "$work/build.log" 2>&1; then
        die "DeviceHive build or artifact preparation failed. Inspect $work/build.log."
    fi
    for tool in "$work"/dist/*; do
        publish_tree "$tool" "$prefix/${tool##*/}"
    done
    touch "$config/build.ready"
}

prepare_admin_console() {
    local work
    if [[ -f $config/admin-console.ready ]]; then
        [[ -f $prefix/admin-www/admin/index.html ]] || die 'The managed Admin Console files are missing.'
        return 0
    fi
    work=$(mktemp -d "$build/admin.XXXXXXXX")
    chown "$build_user:$build_user" "$work"
    install -m 0644 "$script_dir/build-admin-console.sh" "$build/tools/"
    install -d -m 0755 "$build/tools/admin-sass"
    install -m 0644 "$script_dir"/admin-sass/package*.json "$build/tools/admin-sass/"
    printf 'Building the Admin Console. Please wait.\n'
    printf 'Admin Console build log: %s/build.log\n' "$work"
    if ! as_builder bash "$build/tools/build-admin-console.sh" "$work" "$prefix/node-v22.24.0-linux-x64" \
        "$api_prefix" "$auth_prefix" > "$work/build.log" 2>&1; then
        die "Admin Console build failed. Inspect $work/build.log."
    fi
    publish_tree "$work/admin-www" "$prefix/admin-www"
    [[ -f $prefix/admin-www/admin/index.html ]] || die 'The Admin Console build did not publish its entry point.'
    touch "$config/admin-console.ready"
}

# Preserve existing files unless they match a known previous installer version.
install_once() {
    local source=$1 target=$2 permissions=$3 earlier_digest=${4:-} current_digest pending
    [[ ! -L $target ]] || die "Refusing symlink at $target."
    if [[ -f $target ]]; then
        if cmp -s "$source" "$target"; then return 0; fi
        if [[ -n $earlier_digest ]]; then
            current_digest=$(sha256sum -- "$target")
            if [[ ${current_digest%% *} == "$earlier_digest" ]]; then
                pending=$(mktemp "$target.XXXXXXXX")
                install -m "$permissions" "$source" "$pending"
                mv -T -- "$pending" "$target"
                return 0
            fi
        fi
        die "Managed configuration has changed: $target."
    fi
    [[ ! -e $target ]] || die "Unexpected configuration path: $target."
    install -m "$permissions" "$source" "$target"
}

configure_services() {
    local component unit dropin redis_hash
    if [[ ! -e $config/runtime.env ]]; then
        {
            printf 'DEVICEHIVE_DB_USER=devicehive\nDEVICEHIVE_DB_PASSWORD=%s\n' "$(openssl rand -hex 32)"
            printf 'DEVICEHIVE_REDIS_PASSWORD=%s\nJWT_SECRET=%s\n' "$(openssl rand -hex 32)" "$(openssl rand -hex 64)"
            printf 'REDIS_MASTER_HOST=127.0.0.1\nREDIS_MASTER_PORT=6379\n'
        } > "$scratch/runtime.env"
        install_once "$scratch/runtime.env" "$config/runtime.env" 0600
    fi
    [[ -f $config/runtime.env && ! -L $config/runtime.env && $(stat -c '%u:%a' "$config/runtime.env") == '0:600' ]] \
        || die 'Expected a root-only runtime.env file.'
    # Read only the generated credential fields. Never execute dotenv contents as shell code.
    db_password=$(sed -n 's/^DEVICEHIVE_DB_PASSWORD=//p' "$config/runtime.env")
    redis_password=$(sed -n 's/^DEVICEHIVE_REDIS_PASSWORD=//p' "$config/runtime.env")
    [[ $db_password =~ ^[a-f0-9]{64}$ && $redis_password =~ ^[a-f0-9]{64}$ ]] || die 'Invalid managed credential format.'

    for component in common backend frontend auth postgresql pg_hba; do
        if [[ $component == postgresql || $component == pg_hba ]]; then
            cat "$script_dir/config/$component.conf.example" > "$scratch/$component.conf"
            if [[ $component == postgresql ]]; then
                printf "hba_file = '%s/pg_hba.conf'\nunix_socket_directories = '/run/devicehive-native-postgresql'\n" "$config" >> "$scratch/$component.conf"
            fi
            install_once "$scratch/$component.conf" "$config/$component.conf" 0644
        else
            render_app_config "$component" > "$scratch/$component.properties"
            install_once "$scratch/$component.properties" "$config/$component.properties" 0644
        fi
    done
    sed 's|^dir .*|dir /var/lib/devicehive-native-redis|' "$script_dir/config/redis.conf.example" > "$scratch/redis.conf"
    install_once "$scratch/redis.conf" "$config/redis.conf" 0644
    redis_hash=$(printf '%s' "$redis_password" | sha256sum)
    printf 'user default on #%s ~* &* +@all\n' "${redis_hash%% *}" > "$scratch/redis.acl"
    install_once "$scratch/redis.acl" "$config/redis.acl" 0644
    sed '/^singleServerConfig:/a\  password: "${DEVICEHIVE_REDIS_PASSWORD}"' "$prefix/boot/redisson.yaml" > "$scratch/redisson.yaml"
    install_once "$scratch/redisson.yaml" "$config/redisson.yaml" 0644
    for component in kafka zookeeper; do
        install_once "$script_dir/config/$component.properties" "$config/$component.properties" 0644
    done
    configure_nginx
    install_once "$script_dir/proxy-health.mjs" "$prefix/proxy-health.mjs" 0644
    install_once "$script_dir/wait-for-kafka.sh" "$prefix/wait-for-kafka.sh" 0644
    for unit in "$script_dir"/systemd/*.service; do
        if [[ ${unit##*/} == devicehive-native-legacy-device-ws.service ]]; then
            if [[ -n $legacy_device_bind ]]; then
                install_once "$unit" "/etc/systemd/system/${unit##*/}" 0644 \
                    4b395a2c630e69075154585b037704243efcecc55ad5f195ad8a04c7dc25a410
            fi
        else
            install_once "$unit" "/etc/systemd/system/${unit##*/}" 0644
        fi
    done
    for dropin in "$script_dir"/systemd/*.service.d/*.conf; do
        unit="/etc/systemd/system/$(basename -- "$(dirname -- "$dropin")")"
        install -d -m 0755 "$unit"
        install_once "$dropin" "$unit/${dropin##*/}" 0644
    done
    if (( https_port < 1024 )) || { [[ -n $client_site_port ]] && (( client_site_port < 1024 )); }; then
        unit=/etc/systemd/system/devicehive-native-nginx.service.d
        install -d -m 0755 "$unit"
        install_once "$script_dir/systemd/nginx-client-https.conf" "$unit/client-https.conf" 0644
    fi
    cat > "$scratch/ordering.conf" <<'SYSTEMD'
[Unit]
Requires=devicehive-native-java@backend.service
After=devicehive-native-java@backend.service

[Service]
ExecStartPre=/usr/bin/timeout 180s /bin/bash -c 'until (echo >/dev/tcp/127.0.0.1/8000) 2>/dev/null; do sleep 2; done'
SYSTEMD
    for component in auth frontend; do
        unit="/etc/systemd/system/devicehive-native-java@$component.service.d"
        install -d -m 0755 "$unit"
        install_once "$scratch/ordering.conf" "$unit/ordering.conf" 0644
    done
    if [[ -n $legacy_device_bind ]]; then
        {
            printf 'DEVICE_WS_BIND=%s\nDEVICE_WS_PATH=%s/websocket\nDEVICE_WS_AUTHORITY=%s:%s\n' \
                "$legacy_device_bind" "$api_prefix" "$hostname" "$legacy_device_port"
            if [[ $legacy_device_port != 8080 ]]; then printf 'DEVICE_WS_PORT=%s\n' "$legacy_device_port"; fi
        } > "$scratch/legacy-device-ws.env"
        install_once "$scratch/legacy-device-ws.env" "$config/legacy-device-ws.env" 0644
        install_once "$script_dir/legacy-device-ws.mjs" "$prefix/legacy-device-ws.mjs" 0644 \
            80149d3040a9b9e2878eabe25295b9ce4f265e43600990e3979621b2ddace855
        if (( legacy_device_port < 1024 )); then
            unit=/etc/systemd/system/devicehive-native-legacy-device-ws.service.d
            install -d -m 0755 "$unit"
            install_once "$script_dir/systemd/nginx-client-https.conf" "$unit/bind-privileged.conf" 0644
        fi
        printf '[Service]\nEnvironment=SERVER_PORT=%s\n' "$frontend_port" > "$scratch/legacy-port.conf"
        install_once "$scratch/legacy-port.conf" /etc/systemd/system/devicehive-native-java@frontend.service.d/legacy-port.conf 0644
    fi
    systemctl daemon-reload
}

render_app_config() {
    local service=$1 template="$script_dir/config/$1.properties.example"
    case "$service" in
        common)
            # The API info resource reads X-Forwarded-Proto itself. The proxy supplies it.
            sed 's/^server.forward-headers-strategy=.*/server.forward-headers-strategy=none/' "$template"
            ;;
        frontend)
            sed "s|^server.servlet.context-path=.*|server.servlet.context-path=$api_prefix|" "$template"
            printf 'auth.base.url=http://127.0.0.1:8090%s/rest\n' "$auth_prefix"
            ;;
        auth) sed "s|^server.servlet.context-path=.*|server.servlet.context-path=$auth_prefix|" "$template" ;;
        *) cat "$template" ;;
    esac
}

configure_nginx() {
    local tls_pending replacement previous_admin previous_site previous_gateway directory listeners
    if ${device_ws:-false} && ! device_ws_ready; then
        listeners=$(ss -H -ltn 'sport = :8082') || die 'Could not inspect the device WebSocket port.'
        [[ -z $listeners ]] || die 'TCP port 8082 is already in use.'
    fi
    if [[ ! -e $config/tls && ! -L $config/tls ]]; then
        tls_pending=$(mktemp -d "$config/.tls.XXXXXXXX")
        openssl req -x509 -newkey rsa:3072 -noenc -days 365 -subj '/CN=DeviceHive staging' \
            -addext "subjectAltName=DNS:$hostname" -keyout "$scratch/tls.key" -out "$scratch/tls.crt" 2>/dev/null
        install -m 0600 "$scratch/tls.key" "$tls_pending/localhost.key"
        install -m 0644 "$scratch/tls.crt" "$tls_pending/localhost.crt"
        chmod 0755 "$tls_pending"
        mv -T -- "$tls_pending" "$config/tls"
    fi
    [[ ! -L $config/tls && -f $config/tls/localhost.key && -f $config/tls/localhost.crt ]] || die 'Existing TLS files are incomplete.'
    if [[ -n ${client_site_port:-} ]]; then
        for directory in "${client_site_root%/*}" "$client_site_root"; do
            if [[ ! -e $directory && ! -L $directory ]]; then install -d -m 0755 "$directory"; fi
            [[ -d $directory && ! -L $directory ]] || die "Invalid client website directory: $directory."
        done
    fi
    render_nginx "$with_admin_console" "${client_site_port:-}" "${device_ws:-false}" "${frontend_port:-8080}" \
        "${legacy_device_port:-8080}" > "$scratch/nginx.conf"
    if [[ -f $config/nginx.conf && ! -L $config/nginx.conf ]] && ! cmp -s "$scratch/nginx.conf" "$config/nginx.conf"; then
        for previous_gateway in "${device_ws:-false}" false; do
            for previous_site in "${client_site_port:-}" ''; do
                for previous_admin in "$with_admin_console" false; do
                    render_nginx "$previous_admin" "$previous_site" "$previous_gateway" "${frontend_port:-8080}" \
                        "${legacy_device_port:-8080}" > "$scratch/nginx.previous"
                    if cmp -s "$scratch/nginx.previous" "$config/nginx.conf"; then break 3; fi
                    render_nginx "$previous_admin" "$previous_site" "$previous_gateway" > "$scratch/nginx.previous"
                    if cmp -s "$scratch/nginx.previous" "$config/nginx.conf"; then break 3; fi
                done
            done
        done
        if cmp -s "$scratch/nginx.previous" "$config/nginx.conf"; then
            replacement=$(mktemp "$config/.nginx.XXXXXXXX")
            install -m 0644 "$scratch/nginx.conf" "$replacement"
            mv -T -- "$replacement" "$config/nginx.conf"
        fi
    fi
    install_once "$scratch/nginx.conf" "$config/nginx.conf" 0644
}

render_nginx() {
    local cache site_port=${2:-} device_gateway=${3:-false} upstream_port=${4:-8080} device_port=${5:-8080}
    {
        printf 'error_log stderr;\nevents {}\nhttp {\n    access_log off;\n'
        if [[ $1 == true || -n $site_port ]]; then printf '    include /etc/nginx/mime.types;\n'; fi
        for cache in client_body proxy fastcgi uwsgi scgi; do
            printf '    %s_temp_path /run/devicehive-native-nginx/%s;\n' "$cache" "$cache"
        done
        awk -v host="$hostname" -v port="$https_port" -v api="$api_prefix" -v auth="$auth_prefix" -v admin="$1" -v frontend="$upstream_port" '
            /server_name localhost/ {
                sub(/localhost/, host)
                print
                if (frontend == "8081") print "    if ($http_host = \"\") { return 400; }"
                next
            }
            /listen 127.0.0.1:8443/ { sub(/8443/, port) }
            /ssl_certificate_key/ { sub(/\/etc\/devicehive-native\/tls\/localhost.key/, "/run/credentials/devicehive-native-nginx.service/tls.key") }
            /location [=/ ]*\/(api|auth)\// {
                if ($0 ~ /location [=/ ]*\/api\//) sub(/\/api\//, api "/")
                else sub(/\/auth\//, auth "/")
            }
            /proxy_pass http:\/\/127.0.0.1:/ { sub(/\/dh[^;]*;/, ";") }
            /proxy_pass http:\/\/127.0.0.1:8080;/ { sub(/:8080;/, ":" frontend ";") }
            /^    location \/ \{/ && admin == "true" {
                print "    location = /admin { return 302 /admin/; }"
                print "    location /admin/ {"
                print "        root /opt/devicehive-native/admin-www;"
                print "        try_files $uri $uri/ /admin/index.html;"
                print "    }"
                print ""
            }
            { print }
        ' "$script_dir/config/nginx.conf.example"
        if [[ -n $site_port ]]; then
            cat <<NGINX
    server {
        listen 127.0.0.1:$site_port ssl;
        server_name $hostname;
NGINX
            if [[ $upstream_port == 8081 ]]; then
                printf '        if ($http_host = "") { return 400; }\n'
            fi
            cat <<NGINX
        ssl_certificate /etc/devicehive-native/tls/localhost.crt;
        ssl_certificate_key /run/credentials/devicehive-native-nginx.service/tls.key;
        ssl_protocols TLSv1.2 TLSv1.3;
        root $client_site_root;
        index index.html;
        disable_symlinks on;
        location ~ /\. { return 404; }
        location ~* /web[.]config(?:/|$) { return 404; }
        location / { try_files \$uri \$uri/ =404; }
    }
NGINX
        fi
        if $device_gateway; then
            cat <<NGINX
    server {
        listen 127.0.0.1:8082;
        location = $api_prefix/websocket {
            if (\$http_upgrade !~* ^websocket\$) { return 426; }
            proxy_http_version 1.1;
            proxy_set_header Host \$http_host;
            proxy_set_header Forwarded '';
            proxy_set_header X-Forwarded-For \$remote_addr;
            proxy_set_header X-Forwarded-Host \$http_host;
            proxy_set_header X-Forwarded-Proto http;
            proxy_set_header X-Forwarded-Port $device_port;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection \$devicehive_connection_upgrade;
            proxy_read_timeout 15m;
            proxy_pass http://127.0.0.1:$upstream_port;
        }
        location / { return 404; }
    }
NGINX
        fi
        printf '}\n'
    }
}

pg_admin() {
    runuser -u postgres -- env -i PATH=/usr/bin:/bin LC_ALL=C "$pgbin/psql" -X -w -qAt -v ON_ERROR_STOP=1 \
        -h /run/devicehive-native-postgresql -U postgres "$@"
}

wait_for() {
    local attempts=$1 message=$2
    shift 2
    while (( attempts-- > 0 )); do
        if "$@"; then return 0; fi
        sleep 2
    done
    die "$message"
}

start_infrastructure() {
    if [[ ! -f $pgdata/PG_VERSION ]]; then
        install -d -o postgres -g postgres -m 0700 "$pgdata"
        runuser -u postgres -- "$pgbin/initdb" -D "$pgdata" --auth-local=peer --auth-host=scram-sha-256 --encoding=UTF8 --no-locale >/dev/null
    fi
    [[ $(< "$pgdata/PG_VERSION") == 16 ]] || die 'Expected a PostgreSQL 16 data directory.'
    systemctl start devicehive-native-postgresql
    wait_for 20 'PostgreSQL did not accept a local administrator connection.' pg_admin -d postgres -c 'SELECT 1' >/dev/null
    if ! pg_admin -d postgres >/dev/null 2>&1 <<SQL
SELECT 'CREATE ROLE devicehive LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION PASSWORD ''$db_password'''
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'devicehive')
\gexec
SELECT 'CREATE DATABASE devicehive OWNER devicehive'
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'devicehive')
\gexec
SQL
    then die 'Could not provision the managed PostgreSQL role and database.'; fi
    printf '127.0.0.1:5432:devicehive:devicehive:%s\n' "$db_password" > "$scratch/pgpass"
    systemctl start "${core_units[@]}"
    wait_for 18 'Infrastructure readiness failed. Inspect the service journals.' verify_infrastructure
    cat "$scratch/readiness.log"
}

verify_infrastructure() {
    DEVICEHIVE_DB_USER=devicehive PGPASSFILE="$scratch/pgpass" REDISCLI_AUTH="$redis_password" \
        bash "$script_dir/verify.sh" > "$scratch/readiness.log" 2>&1
}

backend_ready() {
    local table
    timeout 2s bash -c '</dev/tcp/127.0.0.1/8000' 2>/dev/null || return 1
    table=$(pg_admin -d devicehive -c "SELECT to_regclass('public.schema_version')" 2>/dev/null) || return 1
    [[ $table == schema_version ]]
}

bootstrap_admin() {
    local password salt digest result
    [[ ! -e $config/admin.ready ]] || return 0
    if [[ ! -e $config/admin-password ]]; then
        openssl rand -hex 24 > "$scratch/admin-password"
        install_once "$scratch/admin-password" "$config/admin-password" 0600
    fi
    [[ $(stat -c '%u:%a' "$config/admin-password") == '0:600' && ! -L $config/admin-password ]] || die 'Expected a root-only admin-password file.'
    password=$(< "$config/admin-password")
    [[ $password =~ ^[a-f0-9]{48}$ ]] || die 'Invalid managed administrator password format.'
    salt=$(openssl rand -base64 18)
    # Match DefaultPasswordProcessor for the bootstrap user in the installer-owned database.
    digest=$(printf '%s%s' "$salt" "$password" | openssl dgst -sha256 -binary | openssl base64 -A)
    result=$(pg_admin -d devicehive 2>/dev/null <<SQL
WITH updated AS (
    UPDATE public.dh_user SET password_hash = '$digest', password_salt = '$salt'
    WHERE id = 1 AND login = 'dhadmin' AND role = 0 RETURNING id
) SELECT count(*) FROM updated;
SQL
    ) || die 'Could not set the staging administrator password.'
    [[ $result == 1 ]] || die 'The expected seeded administrator was not found.'
    touch "$config/admin.ready"
}

tls_route_ready() {
    local status
    status=$(curl --silent --max-time 4 --noproxy '*' --cacert "$config/tls/localhost.crt" --output /dev/null \
        --write-out '%{http_code}' --resolve "$hostname:$https_port:127.0.0.1" "https://$hostname:$https_port$1/rest/info") || return 1
    [[ $status == 200 ]]
}

frontend_endpoint_ready() {
    local response
    response=$(curl --fail --silent --max-time 4 --noproxy '*' --cacert "$config/tls/localhost.crt" \
        --resolve "$hostname:$https_port:127.0.0.1" "https://$hostname:$https_port$api_prefix/rest/info") || return 1
    [[ $response == *"wss://$hostname:$https_port$api_prefix/websocket"* ]]
}

admin_console_ready() {
    local response
    response=$(curl --fail --silent --max-time 4 --noproxy '*' --cacert "$config/tls/localhost.crt" \
        --resolve "$hostname:$https_port:127.0.0.1" "https://$hostname:$https_port/admin/") || return 1
    [[ $response == *'<base href="/admin/">'* ]]
}

client_site_ready() {
    curl --silent --output /dev/null --max-time 4 --noproxy '*' --cacert "$config/tls/localhost.crt" \
        --resolve "$hostname:$client_site_port:127.0.0.1" "https://$hostname:$client_site_port/"
}

device_ws_ready() {
    local status
    status=$(curl --silent --max-time 4 --noproxy '*' --output /dev/null --write-out '%{http_code}' \
        "http://127.0.0.1:8082$api_prefix/websocket") || return 1
    [[ $status == 426 ]]
}

private_frontend_ready() {
    curl --fail --silent --output /dev/null --max-time 4 --noproxy '*' \
        "http://127.0.0.1:$frontend_port$api_prefix/rest/info"
}

legacy_device_ws_ready() {
    local status key
    key=$(openssl rand -base64 16) || return 1
    # A successful upgrade stays open until curl reaches its timeout.
    status=$(curl --silent --http1.1 --max-time 2 --noproxy '*' --output /dev/null --write-out '%{http_code}' \
        -H 'Host:' -H 'Upgrade: websocket' -H 'Connection: Upgrade' \
        -H 'Sec-WebSocket-Version: 13' -H "Sec-WebSocket-Key: $key" \
        "http://$legacy_device_bind:$legacy_device_port$api_prefix/websocket") || [[ $status == 101 ]] || return 1
    [[ $status == 101 ]]
}

start_devicehive() {
    local port addresses address listeners
    local -a listener_ports=(8000 "$frontend_port" 8090 "$https_port")
    systemctl start devicehive-native-java@backend
    wait_for 90 'The DeviceHive backend or Flyway migration did not become ready.' backend_ready
    bootstrap_admin
    if [[ -n $legacy_device_bind ]] && systemctl is-active --quiet devicehive-native-java@frontend &&
        ! private_frontend_ready; then
        systemctl restart devicehive-native-java@frontend
    fi
    systemctl start "${app_units[@]:1}"
    if [[ -n $legacy_device_bind ]]; then
        wait_for 90 'The Java frontend did not become ready on loopback port 8081.' private_frontend_ready
        if ! frontend_endpoint_ready; then systemctl restart devicehive-native-nginx; fi
    fi
    wait_for 90 'The frontend HTTPS route or advertised WSS URL did not match the configured endpoint.' frontend_endpoint_ready
    wait_for 30 'The DeviceHive auth HTTPS route did not become ready.' tls_route_ready "$auth_prefix"
    if { $with_admin_console && ! admin_console_ready; } ||
        { [[ -n $client_site_port ]] && ! client_site_ready; } ||
        { $device_ws && ! device_ws_ready; }; then
        if [[ -n $client_site_port ]] && ! client_site_ready; then
            listeners=$(ss -H -ltn "sport = :$client_site_port") || die 'Could not inspect the client website port.'
            [[ -z $listeners ]] || die "TCP port $client_site_port is in use and the client website is unavailable."
        fi
        if $device_ws && ! device_ws_ready; then
            listeners=$(ss -H -ltn 'sport = :8082') || die 'Could not inspect the device WebSocket port.'
            [[ -z $listeners ]] || die 'TCP port 8082 is in use and the device WebSocket gateway is unavailable.'
        fi
        systemctl restart devicehive-native-nginx
    fi
    if $with_admin_console; then
        wait_for 10 'The Admin Console HTTPS route did not become ready.' admin_console_ready
    fi
    if [[ -n $client_site_port ]]; then
        wait_for 10 'The client website HTTPS listener did not become ready.' client_site_ready
        listener_ports+=("$client_site_port")
    fi
    if $device_ws; then
        wait_for 10 'The device WebSocket gateway did not become ready.' device_ws_ready
        listener_ports+=(8082)
    fi
    for port in "${listener_ports[@]}"; do
        addresses=$(ss -H -ltn | awk -v port="$port" '$4 ~ (":" port "$") {print $4}')
        [[ -n $addresses ]] || die "Expected application listener on port $port."
        while IFS= read -r address; do
            [[ $address == "127.0.0.1:$port" || $address == "[::ffff:127.0.0.1]:$port" ]] || die "Non-loopback application listener on port $port."
        done <<< "$addresses"
    done
    if [[ -n $legacy_device_bind ]]; then
        systemctl start devicehive-native-legacy-device-ws
        wait_for 10 "The legacy device WebSocket listener did not become ready on port $legacy_device_port." legacy_device_ws_ready
        addresses=$(ss -H -ltn "sport = :$legacy_device_port" | awk '{print $4}')
        [[ $addresses == "$legacy_device_bind:$legacy_device_port" ]] || die "Port $legacy_device_port is not confined to the configured device address."
        systemctl enable devicehive-native-legacy-device-ws
    fi
    systemctl enable "${core_units[@]}" "${app_units[@]}"
}
