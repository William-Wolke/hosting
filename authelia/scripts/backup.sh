#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

BACKUP_DIR="${1:-/mnt/storage-box-1/backups/authelia}"
VOLUME_NAME="authelia-data"
SERVICE_NAME="authelia.service"
DATE=$(date '+%Y%m%d-%H%M%S')
ARCHIVE_NAME="authelia-backup-${DATE}.tar.gz"
PARTIAL_ARCHIVE=""
WAS_ACTIVE=false

cleanup() {
    local status=$?
    trap - EXIT

    if [[ "$WAS_ACTIVE" == true ]]; then
        if ! systemctl --user start "$SERVICE_NAME"; then
            echo "ERROR: Failed to restart $SERVICE_NAME." >&2
            status=1
        fi
    fi

    if [[ -n "$PARTIAL_ARCHIVE" ]]; then
        rm -f -- "$PARTIAL_ARCHIVE"
    fi
    exit "$status"
}
trap cleanup EXIT

if [[ "$BACKUP_DIR" == /mnt/storage-box-1/* ]] &&
    ! mountpoint -q /mnt/storage-box-1; then
    echo "ERROR: /mnt/storage-box-1 is not mounted." >&2
    exit 1
fi

if ! podman volume exists "$VOLUME_NAME"; then
    echo "ERROR: Podman volume '$VOLUME_NAME' does not exist." >&2
    exit 1
fi

mkdir -p "$BACKUP_DIR"

if systemctl --user is-active --quiet "$SERVICE_NAME"; then
    WAS_ACTIVE=true
    systemctl --user stop "$SERVICE_NAME"
fi

PARTIAL_ARCHIVE="$BACKUP_DIR/.${ARCHIVE_NAME}.partial"
podman volume export "$VOLUME_NAME" | gzip -c >"$PARTIAL_ARCHIVE"
mv -- "$PARTIAL_ARCHIVE" "$BACKUP_DIR/$ARCHIVE_NAME"
PARTIAL_ARCHIVE=""
(cd "$BACKUP_DIR" && sha256sum "$ARCHIVE_NAME" >"$ARCHIVE_NAME.sha256")

echo "Authelia backup completed: $BACKUP_DIR/$ARCHIVE_NAME"
