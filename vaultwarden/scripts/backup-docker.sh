#!/bin/bash
# Create a migration archive from the existing Docker-backed Vaultwarden data.

set -Eeuo pipefail
umask 077

BACKUP_DIR="${1:?Usage: backup-docker.sh <backup_dir> [volume_name]}"
SOURCE_VOLUME="${2:-vaultwarden-data}"
DOCKER_CONTEXT="${DOCKER_CONTEXT:-local}"
CONTAINER_NAME="vaultwarden_vaultwarden"
RETENTION_DAYS=30
DATE=$(date '+%Y%m%d-%H%M%S')
BACKUP_SUBDIR="${BACKUP_DIR}/${DATE}"
ARCHIVE_NAME="vaultwarden-backup-${DATE}.tar.gz"

if [[ "$DOCKER_CONTEXT" == local ]]; then
    DOCKER_CMD=(docker)
else
    DOCKER_CMD=(docker --context "$DOCKER_CONTEXT")
fi

log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

error() {
    printf 'ERROR: %s\n' "$*" >&2
}

mkdir -p "$BACKUP_SUBDIR"
CONTAINER_ID=$("${DOCKER_CMD[@]}" ps -q -f "name=${CONTAINER_NAME}" | head -1)

if [[ -n "$CONTAINER_ID" ]]; then
    log "Found running Vaultwarden container: $CONTAINER_ID"
    log "Creating a consistent database snapshot with Vaultwarden."
    BACKUP_OUTPUT=$("${DOCKER_CMD[@]}" exec "$CONTAINER_ID" /vaultwarden backup 2>&1) || {
        error "Vaultwarden's built-in database backup failed: $BACKUP_OUTPUT"
        exit 1
    }

    BACKUP_FILE=$(grep -oP "Backup to '\K[^']+" <<<"$BACKUP_OUTPUT" || true)
    case "$BACKUP_FILE" in
        data/db_*.sqlite3) ;;
        *)
            error "Could not determine a safe database backup path from: $BACKUP_OUTPUT"
            exit 1
            ;;
    esac

    "${DOCKER_CMD[@]}" cp "$CONTAINER_ID:/data/." "$BACKUP_SUBDIR/"
    "${DOCKER_CMD[@]}" cp "$CONTAINER_ID:/$BACKUP_FILE" "$BACKUP_SUBDIR/db.sqlite3"
    "${DOCKER_CMD[@]}" exec "$CONTAINER_ID" rm -f "/$BACKUP_FILE"
    rm -f "$BACKUP_SUBDIR/${BACKUP_FILE##*/}" \
        "$BACKUP_SUBDIR/db.sqlite3-wal" "$BACKUP_SUBDIR/db.sqlite3-shm"
else
    if ! "${DOCKER_CMD[@]}" volume inspect "$SOURCE_VOLUME" >/dev/null 2>&1; then
        error "Docker volume '$SOURCE_VOLUME' does not exist."
        exit 1
    fi

    RUNNING_USERS=$("${DOCKER_CMD[@]}" ps -q --filter "volume=$SOURCE_VOLUME")
    if [[ -n "$RUNNING_USERS" ]]; then
        error "Docker volume '$SOURCE_VOLUME' is in use by a running container, but no Vaultwarden container named '$CONTAINER_NAME' was found."
        exit 1
    fi

    log "No running Vaultwarden container found; snapshotting stopped volume '$SOURCE_VOLUME'."
    if ! "${DOCKER_CMD[@]}" run --rm \
        --volume "$SOURCE_VOLUME:/data:ro" \
        --entrypoint sh alpine \
        -c 'test -s /data/db.sqlite3'; then
        error "Volume '$SOURCE_VOLUME' does not contain /data/db.sqlite3."
        exit 1
    fi

    if ! "${DOCKER_CMD[@]}" run --rm \
        --volume "$SOURCE_VOLUME:/data:ro" \
        --entrypoint tar alpine \
        -C /data -cf - . |
        tar -xf - -C "$BACKUP_SUBDIR"; then
        error "Could not export Docker volume '$SOURCE_VOLUME'."
        exit 1
    fi
fi

# Shared-memory state is transient; SQLite will rebuild it from the database
# and any WAL file after restore.
rm -f "$BACKUP_SUBDIR/db.sqlite3-shm"

if [[ ! -s "$BACKUP_SUBDIR/db.sqlite3" ]]; then
    error "Database snapshot is missing or empty."
    exit 1
fi

log "Creating compressed archive."
tar -czf "$BACKUP_DIR/$ARCHIVE_NAME" -C "$BACKUP_DIR" "$DATE"
(
    cd "$BACKUP_DIR"
    sha256sum "$ARCHIVE_NAME" >"$ARCHIVE_NAME.sha256"
)
rm -rf -- "$BACKUP_SUBDIR"

log "Removing backups older than ${RETENTION_DAYS} days."
find "$BACKUP_DIR" -type f \
    \( -name 'vaultwarden-backup-*.tar.gz' -o -name 'vaultwarden-backup-*.tar.gz.sha256' \) \
    -mtime "+${RETENTION_DAYS}" -delete

log "Migration backup completed: $BACKUP_DIR/$ARCHIVE_NAME"
