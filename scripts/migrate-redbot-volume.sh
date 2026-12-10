#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

DOCKER=(docker --context envy)
HOST="william@192.168.0.129"
BACKUP_DIR="/mnt/storage-box-1/backups/redbot"
VOLUME="redbot-data"
SERVICE=""
SCALED_DOWN=false

services=$("${DOCKER[@]}" service ls \
    --filter label=com.docker.stack.namespace=redbot \
    --format '{{.Name}}')
if [[ "$services" == *$'\n'* ]]; then
    echo "Found multiple Redbot Swarm services; refusing migration." >&2
    exit 1
fi
SERVICE="$services"

volume_exists=$(ssh "$HOST" 'podman info >/dev/null && if podman volume exists redbot-data; then echo yes; else echo no; fi')
if [[ -n "$SERVICE" && "$volume_exists" == yes ]]; then
    echo "Refusing to remove the Swarm stack: the rootless redbot-data volume already exists and will not be overwritten." >&2
    exit 1
fi
if [[ "$volume_exists" == yes ]]; then
    echo "Rootless redbot-data already exists; no Swarm volume migration is needed."
    exit 0
fi

"${DOCKER[@]}" volume inspect "$VOLUME" >/dev/null
ssh "$HOST" "mountpoint -q /mnt/storage-box-1 && \
    mkdir -p '$BACKUP_DIR' && test -w '$BACKUP_DIR'" || {
    echo "Backup storage is not mounted or writable at $BACKUP_DIR; refusing migration." >&2
    exit 1
}

restore_swarm() {
    local status=$?
    trap - EXIT
    if (( status != 0 )) && [[ "$SCALED_DOWN" == true && -n "$SERVICE" ]]; then
        local current
        current=$("${DOCKER[@]}" service ls \
            --filter "name=$SERVICE" --quiet)
        if [[ -n "$current" ]]; then
            echo "Migration failed; restoring Swarm service $SERVICE." >&2
            "${DOCKER[@]}" service scale "$SERVICE=1" || status=1
        fi
    fi
    exit "$status"
}
trap restore_swarm EXIT

if [[ -n "$SERVICE" ]]; then
    "${DOCKER[@]}" service scale "$SERVICE=0"
    SCALED_DOWN=true
    echo "Waiting for Redbot to stop before creating its backup..."
fi

for attempt in $(seq 1 30); do
    writers=$("${DOCKER[@]}" ps --quiet --filter "volume=$VOLUME")
    [[ -z "$writers" ]] && break
    sleep 2
done
writers=$("${DOCKER[@]}" ps --quiet --filter "volume=$VOLUME")
if [[ -n "$writers" ]]; then
    echo "Redbot still has running containers using $VOLUME." >&2
    exit 1
fi

backup_file="redbot-data-$(date +%Y%m%d-%H%M%S).tar.gz"
backup_path="$BACKUP_DIR/$backup_file"
ssh "$HOST" "test ! -e '$backup_path' && test ! -e '$backup_path.partial'"

remote_backup_script='
    set -Eeuo pipefail
    umask 077
    path=$1
    partial="${path}.partial"
    trap '\''rm -f -- "$partial"'\'' EXIT
    cat >"$partial"
    gzip -t "$partial"
    mv -- "$partial" "$path"
    trap - EXIT
    cd "$(dirname "$path")"
    sha256sum "$(basename "$path")" >"$(basename "$path").sha256"
    sha256sum --check "$(basename "$path").sha256"
'
printf -v remote_backup_cmd '%q ' bash -c "$remote_backup_script" _ "$backup_path"
"${DOCKER[@]}" run --rm -v "$VOLUME:/source:ro" alpine \
    tar -C /source -czf - . |
    ssh "$HOST" "$remote_backup_cmd"
echo "Verified Redbot data backup: $backup_path"

if [[ -n "$SERVICE" ]]; then
    "${DOCKER[@]}" stack rm redbot
    SCALED_DOWN=false
    for attempt in $(seq 1 30); do
        services=$("${DOCKER[@]}" service ls \
            --filter label=com.docker.stack.namespace=redbot --quiet)
        writers=$("${DOCKER[@]}" ps --quiet --filter "volume=$VOLUME")
        [[ -z "$services" && -z "$writers" ]] && break
        sleep 2
    done
    services=$("${DOCKER[@]}" service ls \
        --filter label=com.docker.stack.namespace=redbot --quiet)
    writers=$("${DOCKER[@]}" ps --quiet --filter "volume=$VOLUME")
    if [[ -n "$services" || -n "$writers" ]]; then
        echo "Timed out waiting for the Redbot Swarm service to stop." >&2
        exit 1
    fi
fi

remote_import_script='
    set -Eeuo pipefail
    path=$1
    podman volume create --label backup=true redbot-data >/dev/null
    if ! bash -o pipefail -c '\''gzip -dc "$1" | podman volume import redbot-data -'\'' _ "$path"; then
        podman volume rm redbot-data
        exit 1
    fi
'
printf -v remote_import_cmd '%q ' bash -c "$remote_import_script" _ "$backup_path"
ssh "$HOST" "$remote_import_cmd"

echo "Migrated Redbot data into the rootless Podman volume."
