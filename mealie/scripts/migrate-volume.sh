#!/usr/bin/env bash
set -euo pipefail

# The rootful system Podman and william's rootless Podman use separate volume
# stores, so the same volume name can safely exist in both stores.
SOURCE_VOLUME="${SOURCE_VOLUME:-mealie-data}"
DEST_VOLUME="${DEST_VOLUME:-mealie-data}"
BACKUP_DIR="${BACKUP_DIR:-$HOME/.local/share/mealie-migration-backup}"
PODMAN="${PODMAN:-podman}"
SUDO="${SUDO:-sudo}"
COPY_IMAGE="${COPY_IMAGE:-docker.io/library/alpine:3.21}"

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<EOF
Usage: $0 {check|backup|migrate}

Copies the rootful system Podman volume into william's rootless Podman volume.
The source volume is retained for rollback.

Environment variables:
  SOURCE_VOLUME  Rootful volume name (default: mealie-data)
  DEST_VOLUME    Rootless volume name (default: mealie-data)
  BACKUP_DIR     Backup directory (default: ~/.local/share/mealie-migration-backup)
  PODMAN         Rootless Podman command (default: podman)
  SUDO           Privilege wrapper for rootful Podman (default: sudo)
  COPY_IMAGE     Image used for streaming/copying (default: docker.io/library/alpine:3.21)
EOF
}

root_volume_exists() {
  $SUDO podman volume inspect "$SOURCE_VOLUME" >/dev/null 2>&1
}

user_volume_exists() {
  $PODMAN volume inspect "$DEST_VOLUME" >/dev/null 2>&1
}

destination_is_empty() {
  $PODMAN run --rm -v "$DEST_VOLUME:/dest" "$COPY_IMAGE" \
    sh -c 'test -z "$(ls -A /dest)"'
}

check() {
  log "Rootful source volume ($SOURCE_VOLUME): $(root_volume_exists && echo present || echo missing)"
  log "Rootless destination volume ($DEST_VOLUME): $(user_volume_exists && echo present || echo missing)"
}

backup() {
  root_volume_exists || die "Rootful Podman volume not found: $SOURCE_VOLUME"
  mkdir -p "$BACKUP_DIR"
  chmod 0700 "$BACKUP_DIR"
  local archive="$BACKUP_DIR/$SOURCE_VOLUME.tar"
  [ ! -e "$archive" ] || die "Backup already exists: $archive (move it aside before making another)"
  log "Archiving rootful volume $SOURCE_VOLUME to $archive"
  $SUDO podman run --rm \
    -v "$SOURCE_VOLUME:/from:ro" \
    -v "$BACKUP_DIR:/backup:Z" \
    "$COPY_IMAGE" sh -c 'tar -cpf /backup/"$1" -C /from .' sh "$SOURCE_VOLUME.tar"
  [ -s "$archive" ] || die "Backup archive is empty: $archive"
  log "Backup complete: $archive"
}

migrate() {
  root_volume_exists || die "Rootful Podman volume not found: $SOURCE_VOLUME"
  command -v "$PODMAN" >/dev/null || die "Rootless Podman command not found: $PODMAN"
  command -v "$SUDO" >/dev/null || die "Privilege wrapper not found: $SUDO"

  if ! user_volume_exists; then
    log "Creating rootless Podman volume: $DEST_VOLUME"
    $PODMAN volume create "$DEST_VOLUME" >/dev/null
  elif ! destination_is_empty; then
    die "Rootless destination volume $DEST_VOLUME is not empty; leaving both volumes untouched"
  fi

  backup
  log "Streaming data from rootful $SOURCE_VOLUME into rootless $DEST_VOLUME"
  $SUDO podman run --rm \
    -v "$SOURCE_VOLUME:/from:ro" "$COPY_IMAGE" \
    sh -c 'tar -cpf - -C /from .' |
    $PODMAN run --rm -i -v "$DEST_VOLUME:/dest:U" "$COPY_IMAGE" \
      sh -c 'tar -xpf - -C /dest'

  log "Migration complete. The rootful source volume and archive were retained."
}

case "${1:-}" in
  check) check ;;
  backup) backup ;;
  migrate) migrate ;;
  *) usage; exit 1 ;;
esac
