# Vaultwarden

Vaultwarden runs as the `william` user through rootless Podman Quadlet. The
container publishes port `8070` on the host for the existing Caddy proxy.

## Migration

1. Copy `.vaultwarden.env.example` to `.vaultwarden.env`, set `DOMAIN` and
   `ADMIN_TOKEN`, then run `make vaultwarden-env`.
2. Run `make vaultwarden`. It creates a Docker Swarm backup, installs the
   rootless Quadlet and user backup units, removes the Swarm stack, starts the
   rootless service, and prompts to restore the backup. The old Docker volume
   is not deleted.

The migration requires the existing `envy` Docker context and the user-level
systemd manager for `william`. If cutover fails, the Make target attempts to
redeploy the Swarm stack.

## Backups and restores

The rootless user timer creates a full Podman volume export every day at 03:00,
stopping Vaultwarden for a consistent snapshot. Archives and SHA-256 files are
stored in `/mnt/storage-box-1/backups/vaultwarden`; backups older than 30 days
are removed.

```bash
make vaultwarden-backup
make vaultwarden-backup-list
make vaultwarden-restore BACKUP=vaultwarden-backup-YYYYMMDD-HHMMSS.tar.gz
```

Restore requires an explicit `yes` confirmation and preserves the current
volume for rollback if importing the selected archive fails.
