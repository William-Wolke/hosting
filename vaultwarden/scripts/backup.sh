#!/bin/bash
set -Eeuo pipefail
umask 077

BACKUP_DIR="${1:-/mnt/storage-box-1/backups/vaultwarden}"
VOLUME_NAME="vaultwarden-data"
SERVICE_NAME="vaultwarden.service"
RETENTION_DAYS=30
DATE=$(date '+%Y%m%d-%H%M%S')
BACKUP_SUBDIR="${BACKUP_DIR}/${DATE}"
ARCHIVE_NAME="vaultwarden-backup-${DATE}.tar.gz"
PARTIAL_ARCHIVE=""
WAS_ACTIVE=false

log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

cleanup() {
    local status=$?
    trap - EXIT

    if [[ "$WAS_ACTIVE" == true ]]; then
        if ! systemctl --user start "$SERVICE_NAME"; then
            log "ERROR: Failed to restart $SERVICE_NAME."
            status=1
        fi
    fi

    if [[ -n "$PARTIAL_ARCHIVE" ]]; then
        rm -f -- "$PARTIAL_ARCHIVE"
    fi
    if [[ -d "$BACKUP_SUBDIR" ]]; then
        rm -rf -- "$BACKUP_SUBDIR"
    fi
    exit "$status"
}
trap cleanup EXIT

if systemctl --user is-active --quiet "$SERVICE_NAME"; then
    WAS_ACTIVE=true
    log "Stopping $SERVICE_NAME for a consistent volume export."
    systemctl --user stop "$SERVICE_NAME"
fi

if ! podman volume exists "$VOLUME_NAME"; then
    log "ERROR: Podman volume '$VOLUME_NAME' does not exist." >&2
    exit 1
fi

if [[ "$BACKUP_DIR" == /mnt/storage-box-1/* ]] &&
    ! mountpoint -q /mnt/storage-box-1; then
    log "ERROR: /mnt/storage-box-1 is not mounted." >&2
    exit 1
fi

mkdir -p "$BACKUP_DIR"
mkdir "$BACKUP_SUBDIR"
log "Exporting Podman volume '$VOLUME_NAME'."
podman volume export "$VOLUME_NAME" | tar -xf - -C "$BACKUP_SUBDIR"

log "Creating compressed archive."
PARTIAL_ARCHIVE="$BACKUP_DIR/$ARCHIVE_NAME.partial"
tar -czf "$PARTIAL_ARCHIVE" -C "$BACKUP_DIR" "$DATE"
mv -- "$PARTIAL_ARCHIVE" "$BACKUP_DIR/$ARCHIVE_NAME"
PARTIAL_ARCHIVE=""
(cd "$BACKUP_DIR" && sha256sum "$ARCHIVE_NAME" >"$ARCHIVE_NAME.sha256")
rm -rf -- "$BACKUP_SUBDIR"

log "Removing backups older than ${RETENTION_DAYS} days."
find "$BACKUP_DIR" -type f \
    \( -name 'vaultwarden-backup-*.tar.gz' -o -name 'vaultwarden-backup-*.tar.gz.sha256' \) \
    -mtime "+${RETENTION_DAYS}" -delete

log "Backup completed: $BACKUP_DIR/$ARCHIVE_NAME"
