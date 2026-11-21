# VaulTLS (Podman Quadlet)

VaulTLS manages TLS/mTLS and SSH certificates. The service runs on the shared
`proxy-net` Podman network for access through Caddy, with persistent application
data stored in the `vaultls-data` volume.

## Configure and deploy

1. Copy `.vaultls.env.example` to `.vaultls.env` and set `VAULTLS_API_SECRET`
   to a generated 32-byte base64 secret (`openssl rand -base64 32`). Set
   `VAULTLS_URL` to the external HTTPS URL used to access the service.
2. Upload the environment file and deploy:

   ```sh
   make vaultls-env
   make vaultls
