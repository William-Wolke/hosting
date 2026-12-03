# Vaultwarden

Vaultwarden runs as the `william` user through rootless Podman Quadlet. The
container publishes port `8070` on the host for the existing Caddy proxy.

## Deployment

Copy `.vaultwarden.env.example` to `.vaultwarden.env`, set `DOMAIN` and
`ADMIN_TOKEN`, then run `make vaultwarden-env` to install the settings for the
`william` user. Run `make vaultwarden` to install or update the rootless
Quadlet and user backup units, reload systemd, and restart Vaultwarden.

The deployment uses the user-level systemd manager for `william` and publishes
port `8070` for the existing Caddy proxy. User lingering keeps the service and
backup timer available after logout and reboot.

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
