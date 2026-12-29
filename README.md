# Self-Hosted Infrastructure

Personal self-hosted services running on Docker Swarm and Podman Quadlet.

## Architecture

**Docker Swarm** was chosen over plain Docker Compose for:
- Native secrets management (no plaintext env files for sensitive data)
- Config management (deploy config files without rebuilding images)
- Rolling updates and health-check-based deployments
- Single-node setup today, easy to scale later if needed

**Rootless Quadlet services:** DuckDNS, Redbot, and `gluetun-qb` run in Podman user services. Gluetun's shared network namespace is why `gluetun-qb` uses Quadlets rather than Docker Swarm.

## Services

| Service | Purpose | Why This One |
|---------|---------|--------------|
| **Caddy** | Reverse proxy, TLS | Automatic HTTPS, simple config, built-in DuckDNS support |
| **CrowdSec** | Security/WAF | Community-driven threat intelligence, Caddy integration |
| **GoAccess** | Traffic analytics | Private real-time dashboard for Caddy access logs |
| **Authelia** | Authentication | Rootless Quadlet; protects private apps and provides OIDC for Mealie, Immich, and Home Assistant |
| **LLDAP** | LDAP directory | Rootless Quadlet; private LDAP backend for Authelia |
| **Vaultwarden** | Password manager | Lightweight Bitwarden-compatible server |
| **WireGuard (wg-easy)** | VPN | Simple UI for WireGuard, easy client management |
| **Technitium** | DNS server | Ad-blocking DNS for VPN clients |
| **Mealie** | Recipe manager | Clean UI, supports OIDC, good recipe import |
| **Uptime Kuma** | Monitoring | Simple uptime monitoring with notifications |
| **Copyparty** | File sharing | Lightweight file server with web UI |
| **qBittorrent** | Torrent client | Runs through gluetun VPN, VueTorrent UI |
| **Prowlarr** | Indexer manager | Manages torrent indexers for *arr apps |
| **Gluetun** | VPN client | Routes container traffic through Mullvad VPN |
| **Red-DiscordBot** | Discord bot | Modular Python bot |
| **DuckDNS** | Dynamic DNS | Rootless Quadlet; updates IP automatically |

## Network Architecture

```
Internet
    │
    ▼
┌─────────┐
│  Caddy  │◄─── TLS termination, CrowdSec filtering
└────┬────┘
     │ proxy-net (overlay)
     ▼
┌─────────────────────────────────┐
│  Services                       │
│  mealie, vaultwarden, searxng,  │
│  authelia, uptime-kuma, etc.    │
└─────────────────────────────────┘
     │
     │ host-published Prowlarr port
     ▼
┌─────────────────────────────────┐
│  gluetun (rootless Quadlet)     │
│  └─► qbittorrent, prowlarr      │──► Mullvad VPN
│      flaresolverr               │
└─────────────────────────────────┘

┌─────────────────────────────────┐
│  Redbot (rootless user Quadlet) │
└─────────────────────────────────┘
```

## Usage

```bash
# Deploy a service
make <service>

# Check status
make swarm-status

# Manage secrets
make check-secrets
make create-secrets

# Prepare gluetun-qb/.env from .env.example with Mullvad WireGuard values
make gluetun-qb-env

# Create a Uptime Kuma Push monitor, save its local URL in the example file,
# then install the Push URL securely on the rootless host
cp gluetun-qb/.uptime-kuma-push.env.example gluetun-qb/.uptime-kuma-push.env
make gluetun-qb-monitor-env

# Prepare DuckDNS credentials, then install and deploy the user Quadlet
cp duckdns/.duckdns.env.example duckdns/.duckdns.env
make duckdns-env
make duckdns
make duckdns-status
# Stop the user service when needed
make duckdns-down

# Deploy rootless Quadlets
make gluetun-qb
# Apply the Prowlarr reverse-proxy upstream change
make caddy
make gluetun-qb-status

make goaccess
make goaccess-status

# Prepare the Discord token in redbot/.redbot.env, then sync and deploy
cp redbot/.redbot.env.example redbot/.redbot.env
make redbot-env
make redbot
make redbot-status

# Stop the rootless stack before manually restoring legacy Compose
make gluetun-qb-down
# docker --context envy compose -f ./gluetun-qb/compose.yml up -d
```

The deployment uses the `william` user's systemd manager and requires user lingering. Gluetun credentials are installed at `~/.config/gluetun-qb/.env` with mode `0600`; keep the local `gluetun-qb/.env` out of version control. The Quadlet units preserve the existing bind mounts and published ports. Gluetun allows the published application ports through its default interface while retaining its VPN routing and kill-switch. Prowlarr is published only on Caddy's rootful `proxy-net` gateway (`10.89.2.1:9696`) because rootless Podman cannot join that network; this keeps its External authentication dependent on the Authelia-protected Caddy route.

Redbot runs as a rootless user service for `william`. The Docker Swarm migration is complete. Store its token in the ignored `redbot/.redbot.env` file; `make redbot-env` syncs it to `~/.config/redbot/redbot.env` with mode `0600`, and `make redbot` deploys and starts the Quadlet using the existing `redbot-data` volume. The rootful nightly Podman backup job does not include rootless volumes, so keep a separate backup of Redbot's data.

DuckDNS runs as a `william` user service and reads `SUBDOMAINS` and `TOKEN` from the ignored `duckdns/.duckdns.env`, installed at `~/.config/duckdns/.duckdns.env` with mode `0600`. `make duckdns` retires the old rootful system Quadlet during cutover. DuckDNS has no persistent volume, so it has no data volume to add to the default labeled-volume backup job.

## Gluetun and application monitoring

Create a **Push** monitor in Uptime Kuma named `Gluetun Mullvad egress`, with a two-minute heartbeat interval and notifications enabled. The rootless timer checks once a minute, so the extra minute is a timeout margin if a check runs late or fails to execute. Copy the monitor token into `gluetun-qb/.uptime-kuma-push.env` using the local URL form `http://127.0.0.1:3001/api/push/<token>`; this reaches Kuma through its host-loopback binding without exposing the token to the LAN. Keep that file private and run `make gluetun-qb-monitor-env` to install it with mode `0600`.

The rootless user timer runs a Mullvad health/egress check every minute and reports its result to that Push monitor. If Gluetun is unhealthy or the Mullvad egress response cannot be verified, the timer stops qBittorrent, Prowlarr, and FlareSolverr. A later successful check starts them again. The apps also bind their systemd lifecycle to Gluetun, while Gluetun's own firewall remains the immediate network kill switch between checks. `make gluetun-qb-status` shows the timer, last monitor run, and container units; use `journalctl --user -u gluetun-qb-vpn-monitor.service` for check details.

Add separate HTTP monitors in Uptime Kuma for the applications so a VPN outage is distinguishable from an individual app outage: qBittorrent and Prowlarr at `http://10.89.2.1:6011/` and `http://10.89.2.1:9696/`, and FlareSolverr at `http://192.168.0.129:8191/`. Enable notifications for these monitors as well. The VPN Push monitor reports tunnel egress; the three HTTP monitors report application reachability.

Back up the existing application data before deployment. `make gluetun-qb` deploys the rootless Quadlets through Ansible. After deployment, verify Gluetun reports healthy, confirm qBittorrent/Prowlarr/FlareSolverr all use the Gluetun network namespace, and check VPN egress and kill-switch behavior before relying on the stack. If rollback is needed, stop the Quadlets first, then start the retained Compose configuration with the Docker command shown above.

## Traffic dashboard

GoAccess runs as a Podman Quadlet with its process set to UID/GID `1000:1000` (`william`), all Linux capabilities dropped, and privilege escalation disabled. Podman assigns the shared Caddy log volume to this UID/GID while mounting it read-only in GoAccess. Caddy serves the generated real-time dashboard at `https://goaccess.<CADDY_DOMAIN>` and proxies its WebSocket updates on HTTPS port 443 to GoAccess's internal port 7890. The route follows the same LAN- and WireGuard-only restriction as other private services; it is not exposed on a host port. `make goaccess` deploys GoAccess through Ansible, then deploys Caddy and CrowdSec. The dashboard only counts requests that reach Caddy, so firewall-dropped traffic and connections to services that bypass Caddy are not included.

`make caddy` deploys the rootful Caddy and CrowdSec Quadlets and their configuration through Ansible. Keep their ignored local environment files private; `make caddy-env` and `make crowdsec-env` sync them to `/etc` with mode `0600`. `make caddy-build` still builds the custom Caddy image before deploying it.

The custom Caddy image includes the MaxMind geolocation matcher. The `ip_block`
snippet is ready for the private proxy, but its import is disabled until a
MaxMind GeoLite2 Country database is installed at
`/etc/caddy/geoip/GeoLite2-Country.mmdb`. Deployment creates
`/etc/caddy/geoip` and mounts it read-only into the container.

See `make help` for all commands.

## LLDAP directory

LLDAP runs as a `william` user Quadlet with a persistent data volume. Its LDAP
port is available only on the private Podman network shared with Authelia; the
web UI is bound to the `proxy-net` gateway (`10.89.2.1:17170`) and served
through Caddy at `https://lldap.<CADDY_DOMAIN>` (LAN and WireGuard only, using
LLDAP's own login).

Create the private environment file and set a base DN plus three independent
random secrets (for example, generate each secret with `openssl rand -hex 32`).
Optionally set `LLDAP_HTTP_URL=https://lldap.<CADDY_DOMAIN>`:

```bash
cp lldap/.lldap.env.example lldap/.lldap.env
make lldap-env
make lldap
```

Browse to `https://lldap.<CADDY_DOMAIN>` from LAN or WireGuard (or, as an
emergency fallback, tunnel directly with
`ssh -L 17170:10.89.2.1:17170 william@192.168.0.129` and open
`http://127.0.0.1:17170`). Sign in as `admin` using the `LLDAP_LDAP_USER_PASS`
value. Keep `admin` as the only member of `lldap_admin`. Add your users,
including `william`, and create an `authelia` service user with the
`lldap_password_manager` permission (required for self-service password changes
and resets; it cannot modify `lldap_admin` accounts). Keep its DN and password
for Authelia's environment file.

## Authelia authentication

Authelia runs as the unprivileged `william` user in rootless Podman. It protects
`uptime.$CADDY_DOMAIN` through Caddy forward authentication while retaining the
existing LAN/WireGuard restriction. Its host port is bound only to the
`proxy-net` gateway (`10.89.2.1:19091` on the host, forwarding to Authelia's
container port `9091`), not to a public or LAN interface.

Prepare the local Authelia environment file:

```bash
cp authelia/.authelia.env.example authelia/.authelia.env
```

Set `CADDY_DOMAIN` to the same domain used by Caddy, generate three separate
random secrets for Authelia's JWT, session, and storage encryption keys, and
set the LDAP base DN, service user's full DN, and password. The LDAP base DN
must match `LLDAP_LDAP_BASE_DN` in `lldap/.lldap.env`. Authelia uses the
`lldap_password_manager` LLDAP service account with self-service password
change, password reset, and 2FA enrollment enabled via SMTP. Set the five
`AUTHELIA_NOTIFIER_SMTP_*` variables (for example, a dedicated Gmail account
with an App Password using `submission://smtp.gmail.com:587`). Also
set `AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET` to a separate random secret
and save the Mealie and Immich client-secret hashes generated in their sections
below to `authelia/.mealie-client-secret.hash` and
`authelia/.immich-client-secret.hash`. The OIDC signing key is generated on the
host during `make authelia` and stored with mode `0600`.

Install the private environment file and deploy:

```bash
make authelia-env
make authelia
make authelia-status
```

The deployment starts Authelia and verifies its health endpoint before
reloading Caddy. For initial LDAP testing, the Uptime Kuma access rule is
temporarily set to `one_factor` (username and password only). Sign in through
`https://auth.$CADDY_DOMAIN` and verify the Uptime Kuma host redirects to
Authelia. Once LDAP sign-in works, change the Uptime Kuma rule to `two_factor`,
redeploy with `make authelia`, and enroll TOTP and/or a WebAuthn credential.
Keep Kuma's own authentication enabled until you've verified two-factor
authentication. Only then, if single-step Authelia access is desired, disable
Kuma's own authentication in **Settings → Security → Disable Auth**. Kuma's
existing port remains bound to host loopback; do not publish it on a LAN or
public interface.

### qBittorrent forward authentication

`qb.$CADDY_DOMAIN` is protected by Authelia `forward_auth` using the
`two_factor` policy and restricted to members of the `qbittorrent-users` LLDAP
group (LAN and WireGuard clients only). Create the `qbittorrent-users` group in
LLDAP and add authorized users to it.

Gluetun publishes port `6011` only on the `proxy-net` gateway
(`10.89.2.1:6011:6011`) so LAN clients cannot bypass Authelia directly. Prowlarr
connects over `localhost:6011` inside the shared Gluetun network namespace, and
Uptime Kuma monitors `http://10.89.2.1:6011/`. In qBittorrent's WebUI settings
(`[WebUI]` section in qBittorrent 5.3+), `LocalHostAuth` is disabled for
Prowlarr, reverse proxy support trusts Caddy (`10.89.2.10`), and
`AuthSubnetWhitelist` bypasses the local login prompt for
`192.168.0.0/24` and `10.8.0.0/24` so authorized users land directly in
VueTorrent after signing into Authelia.

### Prowlarr forward authentication

`prowlarr.$CADDY_DOMAIN` is protected by Authelia `forward_auth` using the
`two_factor` policy and restricted to LAN and WireGuard clients. Access is
limited to members of the `prowlarr-users` LLDAP group. Create that group
manually in LLDAP and add each authorized user; the group is not provisioned
by deployment automation. The route keeps the existing Prowlarr backend at
`10.89.2.1:9696`, bound only to Caddy's `proxy-net` gateway so the Prowlarr
port cannot bypass Authelia from the LAN. Run `make prowlarr-authelia` to deploy
the port binding first, apply the Caddy and Authelia configuration, then switch
Prowlarr's `<AuthenticationMethod>` to `External`. The target saves a timestamped
copy of `config.xml` before stopping Prowlarr for the edit and restarting it.

### Databasement access

`databasement.$CADDY_DOMAIN` is protected by Authelia `forward_auth` using the
`two_factor` policy and restricted to LAN and WireGuard clients. Create the
`databasement-users` LLDAP group and add each authorized user; membership is
required to pass the Authelia gate. The group is managed manually in LLDAP.
Databasement's own login and roles remain enabled behind Authelia.

Databasement also supports signing in through Authelia OIDC. The OIDC client
uses the `databasement-users` group policy and the callback URL
`https://databasement.$CADDY_DOMAIN/oauth/oidc/callback`. Existing Databasement
local login remains available as a fallback. OIDC account linking uses the
email address, so the existing Databasement account should have the same email
as the LLDAP account. Newly created OIDC accounts receive the normal member
role; membership in `databasement-users` grants access through Authelia, not
Databasement administrator privileges.

Databasement resolves `auth.$CADDY_DOMAIN` to the host gateway (`10.89.2.1`)
inside its rootless container so server-side OIDC discovery reaches Caddy's
private Authelia route. Caddy sees these requests from the rootless Podman
gateway (`10.89.1.1`), which is allowed on the `auth` route. Its OIDC client
uses `client_secret_post`, matching Databasement's token exchange. PKCE is not
required because Databasement does not send a PKCE challenge; the client
remains confidential and authenticates with its secret.

Create a separate OIDC client secret and hash with the pinned Authelia image:

```bash
podman run --rm ghcr.io/authelia/authelia:4.39.28 \\
  authelia crypto hash generate pbkdf2 --variant sha512 --random \\
  --random.length 72 --random.charset rfc3986
```

The command prints a plaintext secret and a `Digest` hash. Keep the plaintext
private. Copy the Databasement environment template, set the plaintext OIDC
secret, and replace `<your-domain>` with the domain in
`authelia/.authelia.env`:

```bash
cp databasement/.env.example databasement/.env.databasement
# Edit databasement/.env.databasement and fill in the secret and domain.
```

Run `make databasement-env` to sync the local file to
`~/.config/databasement/.databasement.env` on `william@192.168.0.129`. The
target keeps the existing remote `APP_KEY` (or creates it on first setup),
sets the database, URL, and trusted proxy defaults, and installs the file with
permissions `0600`. Save only the complete `Digest` value (one line, without a
label) locally as `authelia/.databasement-client-secret.hash`. This file is
ignored by Git. Do not send either value in chat or commit it. Then run:

```bash
make authelia-env
make databasement
```

The first command validates and installs the hash for Authelia. The second
restarts Databasement, applies the Authelia client and policy, and reloads
Caddy. Sign in through Authelia and select the Authelia option in Databasement.
If the existing account is not linked, check that its email exactly matches
the LLDAP email; use Databasement's local login to retain access while fixing
the account email.

### Mealie OIDC authentication

Mealie uses Authelia as an OIDC provider, while its Caddy route remains private
to LAN and WireGuard clients. Authelia's OIDC provider is currently documented
as a beta feature. The client requires one factor. Mealie permits OIDC sign-in
only for users in the `mealie-users` LLDAP group and maps `mealie-admins` to
Mealie administrators. Add administrators to both groups. OIDC signup creates
eligible Mealie accounts on first sign-in; `OIDC_AUTO_REDIRECT=false` keeps
Mealie's local login option available, including for existing local accounts.

Generate one client secret and its Authelia hash with the pinned Authelia
image:

```bash
podman run --rm ghcr.io/authelia/authelia:4.39.28 \
  authelia crypto hash generate pbkdf2 --variant sha512 --random \
  --random.length 72 --random.charset rfc3986
```

Use the generated plaintext secret as `OIDC_CLIENT_SECRET` in
`mealie/.mealie.env`. Save only the complete hash, with no label or extra
spaces, to `authelia/.mealie-client-secret.hash`; Authelia reads it from that
private file. Do not put the hash in `.authelia.env`. Both the hash file and
`.env` files are ignored by Git and installed with mode `0600`. Set
`AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET` to a different random secret;
`openssl rand -hex 32` generates an appropriate value.

Create the Mealie environment file and set the Authelia discovery URL to the
same domain configured above:

```bash
cp mealie/.mealie.env.example mealie/.mealie.env
```

Create the `mealie-users` and `mealie-admins` groups in LLDAP, add each
authorized user to `mealie-users`, and add Mealie administrators to both.
Existing Mealie accounts are linked by email; eligible new users are created
when they first sign in.

Deploy or update the authentication and Mealie configuration:

```bash
make authelia-env
make authelia
make mealie-env
make mealie
make authelia-status
```

Mealie runs as a rootless user service for `william`. `make mealie` installs the
user Quadlet, removes any retired rootful Mealie Quadlets, starts the user
service, and reloads Caddy. The nightly Podman backup job includes the rootless
Mealie data volume.

Rootless Mealie publishes port `9925` on the `proxy-net` host gateway
(`10.89.2.1:9925`), and the rootful Caddy route uses that endpoint. Mealie
resolves the public Authelia hostname to the same gateway so server-side OIDC
discovery returns through Caddy. Only the `auth` Caddy route allows requests
from `proxy-net`; the other private proxy routes remain restricted to LAN and
WireGuard clients. Mealie trusts forwarded headers only from Caddy's fixed
container address so generated OIDC callback URLs use HTTPS. Verify that
authorized users can sign in through OIDC, OIDC sign-in is rejected for users
outside the configured LLDAP group, admins receive the Mealie admin role, and
the local login option still works.

### Immich OIDC authentication

Immich uses Authelia OIDC while Caddy keeps `immich.$CADDY_DOMAIN` restricted
to LAN and WireGuard clients. Authelia permits only members of the manually
created `immich-users` LLDAP group and requires two-factor authentication.
Create the group in LLDAP and add each authorized user; the group is not
provisioned automatically. The Immich container resolves the Authelia issuer
through Caddy's internal address so server-side OIDC discovery is allowed by
the private Authelia route.

Generate a distinct client secret and Authelia hash with the pinned image:

```bash
podman run --rm ghcr.io/authelia/authelia:4.39.28 \
  authelia crypto hash generate pbkdf2 --variant sha512 --random \
  --random.length 72 --random.charset rfc3986
```

Use the plaintext secret in Immich's OIDC settings and save only the complete
hash to `authelia/.immich-client-secret.hash`. Keep this hash separate from
Mealie's. `make authelia-env` installs both hashes with mode `0600`.

In Immich, open **Administration → Settings → Authentication Settings → OAuth
Authentication** and configure:

| Setting | Value |
| --- | --- |
| Issuer URL | `https://auth.$CADDY_DOMAIN` |
| Client ID | `immich` |
| Client Secret | The generated plaintext secret |
| Scope | `openid email profile` |
| Token endpoint authentication method | `client_secret_post` |
| ID token signing algorithm | `RS256` |
| Userinfo signing algorithm | `RS256` |
| Auto register | Enabled |
| Mobile redirect URI override | Disabled |

Enable OAuth, then have existing Immich users sign in with Authelia and link
their existing accounts before disabling password login. New eligible group
members can be registered through OAuth. Once account linking is complete,
disable **Password Authentication** in Immich's authentication settings so
interactive sign-ins require Authelia 2FA. Existing Immich sessions are not
ended by disabling password login; revoke them separately if needed.

Deploy Authelia after preparing both client hashes:

```bash
make authelia-env
make authelia
make authelia-status
```

Verify a group member completes 2FA in web and mobile OAuth sign-in, and a
non-member is denied by Authelia.

### Home Assistant OIDC authentication

Home Assistant uses the HACS **OpenID Connect** integration
([hass-oidc-auth](https://github.com/christiaangoossens/hass-oidc-auth)) with
Authelia as its OIDC provider. HACS is already enabled in Home Assistant. In
HACS, install **OpenID Connect** from the default repositories and restart
Home Assistant before deploying the YAML configuration.

Create the `homeassistant-users` and `homeassistant-admins` groups in LLDAP.
Add every authorized user to `homeassistant-users`; add HA administrators to
both groups. The Authelia client authorization policy denies users outside
`homeassistant-users` and requires two-factor authentication for members.
The OIDC groups claim maps `homeassistant-admins` to HA administrators and
`homeassistant-users` to regular users.

The Home Assistant client is a public OIDC client protected by PKCE, so it has
no client secret. Its callback is
`https://homeassistant.<CADDY_DOMAIN>/auth/oidc/callback`. The HA config trusts
Caddy at `10.89.2.10` for forwarded request headers. The HA container also
resolves `auth.<CADDY_DOMAIN>` to Caddy's internal address, so it can reach the
HTTPS discovery document through `proxy-net` without public DNS hairpinning.
Restart/redeploy Authelia and Home Assistant after installing the HACS
integration and applying config:

```bash
make authelia
make homeassistant
```

The OpenID Connect integration keeps Home Assistant's local login available
as a recovery path. That local login does not pass through Authelia, so it
does not enforce Authelia 2FA; use it only for recovery. OIDC-created users
are separate from existing HA users by default, so do not enable automatic
username linking without reviewing the integration's account-linking
implications. Verify that an enrolled member of `homeassistant-users` can
complete 2FA and sign in, a non-member is denied, and a member of
`homeassistant-admins` receives the HA administrator role.

The Authelia SQLite database is in the rootless `authelia-data` volume. For a consistent backup of the SQLite database volume:

```bash
make authelia-backup
```

The backup script stops Authelia during export and restarts it afterward. If a
user ever loses all of their 2FA devices, an admin can clear them with:

```bash
podman exec authelia authelia storage user totp delete <username>
podman exec authelia authelia storage user webauthn delete <username>
```

Back up `~/.config/authelia` and `~/.config/lldap` separately and securely; they
contain secrets and configuration. Back up the `lldap-data` volume as well.
`make authentik-down` removes the retired Authentik Swarm stack but does not
delete its old volumes. The repository no longer deploys Authentik.
