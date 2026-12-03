#!/bin/bash
set -Eeuo pipefail
umask 077

VOLUME_NAME="vaultwarden-data"
SERVICE_NAME="vaultwarden.service"

error() {
    printf 'ERROR: %s\n' "$*" >&2
}

if (( $# != 1 )); then
    error "Usage: $0 <backup_archive.tar.gz>"
    exit 1
fi

BACKUP_ARCHIVE=$1
if [[ ! -f "$BACKUP_ARCHIVE" ]]; then
    error "Backup archive not found: $BACKUP_ARCHIVE"
    exit 1
fi

CHECKSUM_FILE="${BACKUP_ARCHIVE}.sha256"
if [[ -f "$CHECKSUM_FILE" ]]; then
    expected=$(awk 'NR == 1 {print $1}' "$CHECKSUM_FILE")
    actual=$(sha256sum "$BACKUP_ARCHIVE" | awk '{print $1}')
    if [[ -z "$expected" || "$expected" != "$actual" ]]; then
        error "Checksum verification failed."
        exit 1
    fi
else
    printf 'WARNING: No checksum file found; skipping checksum verification.\n' >&2
fi

TEMP_DIR=$(mktemp -d)
PRESERVE_TEMP=false
cleanup() {
    if [[ "$PRESERVE_TEMP" != true ]]; then
        rm -rf -- "$TEMP_DIR"
    fi
}
trap cleanup EXIT

if ! tar -tzf "$BACKUP_ARCHIVE" >"$TEMP_DIR/archive-list"; then
    error "Could not read backup archive."
    exit 1
fi
while IFS= read -r entry; do
    case "$entry" in
        /*|../*|*/../*|*/..)
            error "Unsafe path in backup archive: $entry"
            exit 1
            ;;
    esac
done <"$TEMP_DIR/archive-list"

tar -xzf "$BACKUP_ARCHIVE" -C "$TEMP_DIR"
BACKUP_SUBDIR=$(find "$TEMP_DIR" -mindepth 1 -maxdepth 1 -type d -name '20*' -print -quit)
if [[ -z "$BACKUP_SUBDIR" || ! -f "$BACKUP_SUBDIR/db.sqlite3" ]]; then
    error "A timestamped Vaultwarden backup containing db.sqlite3 was not found."
    exit 1
fi

printf 'This will replace the contents of the rootless Podman volume %s.\n' "$VOLUME_NAME"
read -r -p "Continue? Type 'yes' to restore: " CONFIRM
if [[ "$CONFIRM" != yes ]]; then
    error "Restore cancelled."
    exit 1
fi

WAS_ACTIVE=false
if systemctl --user is-active --quiet "$SERVICE_NAME"; then
    WAS_ACTIVE=true
fi
systemctl --user stop "$SERVICE_NAME"

RESTORE_TAR="$TEMP_DIR/restore.tar"
tar -C "$BACKUP_SUBDIR" -cf "$RESTORE_TAR" .

ROLLBACK_TAR="$TEMP_DIR/rollback.tar"
HAD_VOLUME=false
if podman volume exists "$VOLUME_NAME"; then
    HAD_VOLUME=true
    if ! podman volume export "$VOLUME_NAME" >"$ROLLBACK_TAR"; then
        error "Could not preserve the current volume; leaving it unchanged."
        if [[ "$WAS_ACTIVE" == true ]]; then
            systemctl --user start "$SERVICE_NAME"
        fi
        exit 1
    fi
    podman volume rm "$VOLUME_NAME"
fi

restore_volume() {
    podman volume create "$VOLUME_NAME" >/dev/null
    podman volume import "$VOLUME_NAME" "$1"
}

if ! restore_volume "$RESTORE_TAR"; then
    error "Restore import failed; attempting to recover the previous volume."
    podman volume rm "$VOLUME_NAME" >/dev/null 2>&1 || true
    if [[ "$HAD_VOLUME" == true ]]; then
        if ! restore_volume "$ROLLBACK_TAR"; then
            PRESERVE_TEMP=true
            error "Rollback failed. The saved previous volume is preserved at $ROLLBACK_TAR."
            exit 1
        fi
    fi
    if [[ "$WAS_ACTIVE" == true && "$HAD_VOLUME" == true ]]; then
        systemctl --user start "$SERVICE_NAME"
    fi
    exit 1
fi

if [[ "$WAS_ACTIVE" == true ]]; then
    systemctl --user start "$SERVICE_NAME"
fi
printf 'Restore completed. Verify that you can log in to Vaultwarden.\n'
