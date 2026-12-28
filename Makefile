# Docker Swarm Hosting Infrastructure
# ====================================
# Most commands use the 'envy' Docker context or deploy rootful Quadlets to the remote server.
# gluetun-qb, Authelia, Vaultwarden, Copyparty, and DuckDNS use rootless Podman Quadlets.
#
# Initial Setup (run once):
#   1. Configure docker context: docker context create envy --docker "host=ssh://user@host"
#   2. Initialize swarm:         make swarm-init
#   3. Create networks:          make create-networks
#   4. Create secrets:           make create-secrets
#   5. Create configs:           make create-configs
#
# Usage:
#   make help               Show all available commands
#   make <service>          Deploy/redeploy a service stack
#   make swarm-status       Check swarm and deployed stacks

DOCKER := docker --context envy

.PHONY: help swarm-init swarm-status create-networks stop-compose recreate-networks \
        check-secrets create-secrets create-configs update-configs \
        check-volumes inspect-volumes backup-volumes migrate-volumes \
        mealie caddy caddy-build caddy-reload caddy-env redbot redbot-env redbot-swarm-remove \
        redbot-down redbot-status vaultwarden vaultwarden-env \
        vaultwarden-backup-install vaultwarden-backup vaultwarden-backup-list vaultwarden-restore \
        gluetun-qb gluetun-qb-env gluetun-qb-monitor-env gluetun-qb-up gluetun-qb-down gluetun-qb-status \
        copyparty technitium tasks crafty tech coredns authentik-down homeassistant \
	podman-volume-backup-install immich immich-env immich-pull immich-status immich-gpu-info \
	mealie mealie-env mealie-status \
	wg-easy wg-easy-env wg-easy-status \
	duckdns duckdns-env duckdns-status duckdns-down lldap lldap-env lldap-status lldap-down \
	authelia prowlarr-authelia authelia-env authelia-secret-check authelia-validate authelia-status authelia-down authelia-backup \
	databasement databasement-env
	
# =============================================================================
# Help
# =============================================================================

help:
	@echo "Service Deployment:"
	@echo "  mealie           Recipe manager"
	@echo "  caddy            Deploy Quadlet units for caddy + crowdsec"
	@echo "  goaccess         Deploy private Caddy traffic dashboard"
	@echo "  caddy-build      Build caddy image on remote host, then deploy"
	@echo "  caddy-reload     Reload caddy config without full restart"
	@echo "  caddy-env        Upload remotes .env file for caddy"
	@echo "  redbot           Install/redeploy Redbot as a rootless user Quadlet"
	@echo "  redbot-env       Install the Redbot token for william's user service"
	@echo "  redbot-swarm-remove  Cut over from Swarm, migrate data, and remove the old stack"
	@echo "  redbot-down      Stop the rootless Redbot user service"
	@echo "  redbot-status    Show rootless and Swarm Redbot status"
	@echo "  vaultwarden      Deploy or update rootless Vaultwarden Quadlet"
	@echo "  vaultwarden-env  Install Vaultwarden environment settings"
	@echo "  vaultwarden-backup-install  Install the rootless backup timer"
	@echo "  vaultwarden-backup  Run a backup now"
	@echo "  vaultwarden-backup-list  List available backups"
	@echo "  vaultwarden-restore  Restore a named backup"
	@echo "  wg-easy          WireGuard VPN management UI"
	@echo "  gluetun-qb                Stop legacy Compose containers and deploy rootless Quadlets"
	@echo "  gluetun-qb-env            Upload Gluetun credentials for the rootless user service"
	@echo "  gluetun-qb-monitor-env    Upload the Uptime Kuma Push URL for VPN monitoring"
	@echo "  gluetun-qb-down           Stop the rootless Gluetun Quadlet stack"
	@echo "  gluetun-qb-status         Show rootless Gluetun Quadlet and monitor status"
	@echo "  duckdns          Deploy DuckDNS as a rootless user Quadlet"
	@echo "  duckdns-env      Install DuckDNS credentials for william's user service"
	@echo "  duckdns-status   Show DuckDNS user service status"
	@echo "  duckdns-down     Stop the DuckDNS user service"
	@echo "  copyparty        Deploy the rootless Copyparty Quadlet"
	@echo "  uptime-kuma      Deploy Uptime Kuma Quadlet units"
	@echo "  uptime-kuma-env  Upload uptime-kuma/.uptime-kuma.env"
	@echo "  uptime-kuma-status Show Uptime Kuma service status"
	@echo "  authelia         Deploy the rootless Authelia Quadlet and reload Caddy"
	@echo "  prowlarr-authelia Apply the Prowlarr Authelia policy and Caddy route"
	@echo "  authelia-env     Install Authelia secrets and LLDAP bind credentials"
	@echo "  authelia-validate Validate the remote Authelia configuration"
	@echo "  authelia-status  Show Authelia unit and host-port health"
	@echo "  authelia-down    Stop the rootless Authelia service"
	@echo "  authelia-backup  Export the rootless Authelia data volume"
	@echo "  lldap            Deploy the rootless LLDAP Quadlet user service"
	@echo "  lldap-env        Install LLDAP secrets for the rootless user service"
	@echo "  lldap-status     Show LLDAP unit and health status"
	@echo "  lldap-down       Stop the rootless LLDAP service"
	@echo "  authentik-down   Remove the legacy Authentik Swarm stack"
	@echo "  immich           Deploy Quadlet units for immich (server, ML, postgres, valkey)"
	@echo "  immich-env       Upload immich/.immich.env to /etc/immich/.immich.env"
	@echo "  immich-pull      Pre-pull immich images"
	@echo "  immich-status    Show status of all immich units"
	@echo "  immich-gpu-info  Show AMD GPU devices + gfx target for HSA_OVERRIDE_GFX_VERSION"
	@echo "  mealie           Deploy Quadlet units for mealie"
	@echo "  mealie-env       Upload the rootless Mealie environment file"
	@echo "  mealie-status    Show rootless Mealie service status"
	@echo "  wg-easy          Deploy Quadlet units for wg-easy"
	@echo "  wg-easy-env      Upload wg-easy/.wg-easy.env to /etc/wg-easy/.wg-easy.env"
	@echo "  wg-easy-status   Show wg-easy service status"
	@echo "  music-assistant        Deploy Music Assistant Quadlet units"
	@echo "  music-assistant-status Show Music Assistant service status"
	@echo "  databasement    Deploy Databasement behind Caddy and Authelia"
	@echo "  databasement-env Sync databasement/.env.databasement to the remote host"
	@echo ""
	@echo "Note: gluetun-qb uses rootless Podman Quadlets to share Gluetun's network namespace."

# =============================================================================
# Swarm Setup (run once during initial setup)
# =============================================================================

# Initialize Docker Swarm on remote server
# Only needs to be run once - idempotent (safe to run multiple times)
swarm-init:
	@echo "Checking Swarm status..."
	@if $(DOCKER) info 2>/dev/null | grep -q "Swarm: active"; then \
		echo "Swarm is already initialized."; \
		$(DOCKER) node ls; \
	else \
		echo "Initializing Swarm..."; \
		$(DOCKER) swarm init; \
		echo "Swarm initialized successfully."; \
	fi

# Check Swarm status and node information
swarm-status:
	@echo "Swarm Status:"
	@$(DOCKER) info 2>/dev/null | grep -E "^(Swarm|NodeID|Is Manager|Managers|Nodes):" || echo "Swarm not initialized"
	@echo ""
	@echo "Nodes:"
	@$(DOCKER) node ls 2>/dev/null || echo "No swarm nodes (swarm not initialized)"
	@echo ""
	@echo "Stacks:"
	@$(DOCKER) stack ls 2>/dev/null || echo "No stacks deployed"

# Create required overlay networks for services
# - proxy-net: shared network for reverse proxy access to services
# - wg-easy: WireGuard VPN network with specific subnet for Technitium DNS
create-networks:
	@echo "Creating overlay networks..."
	@$(DOCKER) network create --driver overlay --attachable proxy-net 2>/dev/null && \
		echo "Created: proxy-net" || \
		echo "Exists:  proxy-net"
	@$(DOCKER) network create --driver overlay --attachable wg-easy 2>/dev/null && \
		echo "Created: wg-easy" || \
		echo "Exists:  wg-easy"

	@$(DOCKER) network create --driver overlay --attachable caddy_crowdsec 2>/dev/null && \
		echo "Created: caddy_crowdsec" || \
		echo "Exists:  caddy_crowdsec"
	@echo ""
	@echo "Networks:"
	@$(DOCKER) network ls --filter driver=overlay


# =============================================================================
# Secret and Config Management
# =============================================================================

check-secrets:
	./scripts/manage-secrets.sh check

create-secrets:
	./scripts/manage-secrets.sh create

create-configs:
	./scripts/manage-secrets.sh configs

update-configs:
	./scripts/manage-secrets.sh update-configs

# =============================================================================
# Volume Management
# =============================================================================

check-volumes:
	./scripts/migrate-volumes.sh check

inspect-volumes:
	./scripts/migrate-volumes.sh inspect

backup-volumes:
	./scripts/migrate-volumes.sh backup /tmp/volume-backups

migrate-volumes:
	./scripts/migrate-volumes.sh migrate

# =============================================================================
# Services - Core Infrastructure
# =============================================================================

# Reverse proxy - requires caddy-custom:latest image to be built first
caddy:
	scp ./caddy/caddy.container ./caddy/crowdsec.container \
		./caddy/caddy-data.volume ./caddy/caddy-config.volume ./caddy/caddy-logs.volume \
		./goaccess/goaccess-report.volume \
		./caddy/proxy-net.network ./caddy/crowdsec-db.volume ./caddy/crowdsec.network \
		./caddy/conf/Caddyfile ./caddy/crowdsec/acquis.yaml \
		william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo mkdir -p /etc/caddy /etc/crowdsec /etc/containers/systemd && \
		sudo install -Dm644 /tmp/caddy.container /etc/containers/systemd/caddy.container && \
		sudo install -Dm644 /tmp/crowdsec.container /etc/containers/systemd/crowdsec.container && \
		sudo install -Dm644 /tmp/caddy-data.volume /etc/containers/systemd/caddy-data.volume && \
		sudo install -Dm644 /tmp/caddy-config.volume /etc/containers/systemd/caddy-config.volume && \
		sudo install -Dm644 /tmp/caddy-logs.volume /etc/containers/systemd/caddy-logs.volume && \
		sudo install -Dm644 /tmp/goaccess-report.volume /etc/containers/systemd/goaccess-report.volume && \
		sudo install -Dm644 /tmp/crowdsec-db.volume /etc/containers/systemd/crowdsec-db.volume && \
	sudo install -Dm644 /tmp/crowdsec.network /etc/containers/systemd/crowdsec.network && \
	sudo install -Dm644 /tmp/proxy-net.network /etc/containers/systemd/proxy-net.network && \
		sudo install -Dm644 /tmp/Caddyfile /etc/caddy/Caddyfile && \
		sudo install -Dm644 /tmp/acquis.yaml /etc/crowdsec/acquis.yaml && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart crowdsec.service && \
		sudo systemctl restart caddy.service && \
		sudo systemctl status crowdsec.service --no-pager && \
		sudo systemctl status caddy.service --no-pager \
	'

# GoAccess traffic dashboard
.PHONY: goaccess goaccess-install goaccess-status

goaccess: goaccess-install
	@$(MAKE) caddy

goaccess-install:
	scp ./goaccess/goaccess.container ./goaccess/goaccess-report.volume \
		./caddy/caddy-logs.volume ./caddy/proxy-net.network \
		william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo test -s /etc/caddy/.caddy.env || { echo "Missing /etc/caddy/.caddy.env - configure Caddy first"; exit 1; } && \
		sudo mkdir -p /etc/goaccess /etc/containers/systemd && \
		domain=$$(sudo awk -F= '\''$$1 == "CADDY_DOMAIN" { value=substr($$0, index($$0, "=") + 1); if (value !~ /^[A-Za-z0-9.-]+$$/) exit 2; print value; found=1; exit } END { if (!found) exit 1 }'\'' /etc/caddy/.caddy.env) && \
		printf "log-format CADDY\nreal-time-html true\noutput /var/www/goaccess/index.html\naddr 0.0.0.0\nport 7890\nws-url wss://goaccess.%s:443\norigin https://goaccess.%s\n" "$$domain" "$$domain" | sudo install -Dm644 /dev/stdin /etc/goaccess/goaccess.conf && \
		for f in goaccess.container goaccess-report.volume caddy-logs.volume proxy-net.network; do \
			sudo install -Dm644 /tmp/$$f /etc/containers/systemd/$$f && rm -f /tmp/$$f; \
		done && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart goaccess.service && \
		sudo systemctl status goaccess.service --no-pager \
	'

goaccess-status:
	ssh -t william@192.168.0.129 '\
		sudo systemctl status goaccess.service --no-pager && \
		sudo podman ps --filter name=goaccess \
	'

# Build custom caddy image on the remote host, then deploy Quadlet units
caddy-build:
	scp ./caddy/Dockerfile ./caddy/entrypoint.sh william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		rm -rf /tmp/caddy-build && \
		mkdir -p /tmp/caddy-build && \
		mv /tmp/Dockerfile /tmp/caddy-build/Dockerfile && \
		mv /tmp/entrypoint.sh /tmp/caddy-build/entrypoint.sh && \
		sudo podman build -t localhost/caddy-custom:latest /tmp/caddy-build \
	'
	@$(MAKE) caddy

caddy-env:
	@test -s ./caddy/.caddy.env || { echo "Missing or empty caddy/.caddy.env"; exit 1; }
	@chmod 600 ./caddy/.caddy.env
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.caddy-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./caddy/.caddy.env "$$host:$$stage/.caddy.env"; \
	ssh -t "$$host" "sudo install -d -m 0755 /etc/caddy && \
		sudo install -o root -g root -m 0600 \
		'$$stage/.caddy.env' /etc/caddy/.caddy.env"
	@echo "Environment uploaded. Run make caddy to recreate the container with the new values."

crowdsec-env:
	@test -s ./caddy/.crowdsec.env || { echo "Missing or empty caddy/.crowdsec.env"; exit 1; }
	@chmod 600 ./caddy/.crowdsec.env
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.crowdsec-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./caddy/.crowdsec.env "$$host:$$stage/.crowdsec.env"; \
	ssh -t "$$host" "sudo install -d -m 0755 /etc/crowdsec && \
		sudo install -o root -g root -m 0600 \
		'$$stage/.crowdsec.env' /etc/crowdsec/.crowdsec.env"
	@echo "Uploaded /etc/crowdsec/.crowdsec.env"
	@echo "Run 'make caddy' to recreate the container with the new values."

# Reload Caddy configuration using the container's existing environment
caddy-reload:
	scp ./caddy/conf/Caddyfile william@192.168.0.129:/tmp/Caddyfile
	ssh -t william@192.168.0.129 '\
		sudo install -Dm644 /tmp/Caddyfile /etc/caddy/Caddyfile && \
		sudo podman exec caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile \
	'

# Stop the retired Authentik stack without removing its persistent volumes.
authentik-down:
	$(DOCKER) stack rm authentik

LLDAP_UNITS := lldap.container lldap-data.volume authelia-lldap.network
AUTHELIA_HOST := william@192.168.0.129

lldap:
	scp $(addprefix ./lldap/,$(LLDAP_UNITS)) $(AUTHELIA_HOST):/tmp/
	ssh -t $(AUTHELIA_HOST) '\
		test -s "$$HOME/.config/lldap/.lldap.env" || { echo "Missing ~/.config/lldap/.lldap.env - run make lldap-env first"; exit 1; }; \
		install -d -m 0700 "$$HOME/.config/lldap" "$$HOME/.config/containers/systemd" && \
		install -m 0644 /tmp/lldap.container /tmp/lldap-data.volume /tmp/authelia-lldap.network "$$HOME/.config/containers/systemd/" && \
		rm -f /tmp/lldap.container /tmp/lldap-data.volume /tmp/authelia-lldap.network && \
		sudo loginctl enable-linger william && \
		systemctl --user daemon-reload && \
		systemctl --user restart lldap.service'
	$(MAKE) caddy-reload

lldap-env:
	@test -s ./lldap/.lldap.env || { echo "Missing ./lldap/.lldap.env (copy .lldap.env.example and set the base DN and secrets)"; exit 1; }
	@grep -q '^LLDAP_JWT_SECRET=.' ./lldap/.lldap.env || { echo "Set LLDAP_JWT_SECRET in ./lldap/.lldap.env"; exit 1; }
	@grep -q '^LLDAP_KEY_SEED=.' ./lldap/.lldap.env || { echo "Set LLDAP_KEY_SEED in ./lldap/.lldap.env"; exit 1; }
	@grep -q '^LLDAP_LDAP_BASE_DN=.' ./lldap/.lldap.env || { echo "Set LLDAP_LDAP_BASE_DN in ./lldap/.lldap.env"; exit 1; }
	@grep -q '^LLDAP_LDAP_USER_PASS=.' ./lldap/.lldap.env || { echo "Set LLDAP_LDAP_USER_PASS in ./lldap/.lldap.env"; exit 1; }
	@! grep -q 'REPLACE_ME' ./lldap/.lldap.env || { echo "Replace all REPLACE_ME values in ./lldap/.lldap.env"; exit 1; }
	@chmod 600 ./lldap/.lldap.env
	@set -eu; \
	host=$(AUTHELIA_HOST); \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.lldap-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./lldap/.lldap.env "$$host:$$stage/"; \
	ssh "$$host" "install -d -m 0700 \"\$$HOME/.config/lldap\" && \
		install -m 0600 \"$$stage/.lldap.env\" \"\$$HOME/.config/lldap/.lldap.env\""
	@echo "Installed LLDAP secrets under ~/.config/lldap with mode 0600."

lldap-status:
	ssh $(AUTHELIA_HOST) '\
		systemctl --user status lldap.service --no-pager && \
		podman ps --filter name=lldap && \
		podman exec lldap /app/lldap healthcheck'

lldap-down:
	ssh $(AUTHELIA_HOST) 'systemctl --user stop lldap.service'

# Install and start rootless Authelia, then apply its Caddy routes and policies.
AUTHELIA_UNITS := authelia.container authelia-data.volume
authelia: authelia-secret-check
	scp $(addprefix ./authelia/,$(AUTHELIA_UNITS)) \
		./authelia/configuration.yml ./authelia/scripts/backup.sh \
		./lldap/authelia-lldap.network $(AUTHELIA_HOST):/tmp/
	ssh $(AUTHELIA_HOST) '\
		test -s "$$HOME/.config/authelia/.authelia.env" || { echo "Missing ~/.config/authelia/.authelia.env - run make authelia-env first"; exit 1; }; \
		test -s "$$HOME/.config/authelia/mealie-client-secret.hash" || { echo "Missing ~/.config/authelia/mealie-client-secret.hash - run make authelia-env first"; exit 1; }; \
		test -s "$$HOME/.config/authelia/immich-client-secret.hash" || { echo "Missing ~/.config/authelia/immich-client-secret.hash - run make authelia-env first"; exit 1; }; \
		test -s "$$HOME/.config/authelia/databasement-client-secret.hash" || { echo "Missing ~/.config/authelia/databasement-client-secret.hash - run make authelia-env first"; exit 1; }; \
		systemctl --user is-active --quiet lldap.service || { echo "LLDAP is not active - run make lldap first"; exit 1; }; \
		install -d -m 0700 "$$HOME/.config/authelia" "$$HOME/.config/containers/systemd" "$$HOME/.local/bin" && \
		if [ ! -s "$$HOME/.config/authelia/oidc-private.pem" ]; then \
			rm -f "$$HOME/.config/authelia/oidc-private.pem.tmp" && \
			openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$$HOME/.config/authelia/oidc-private.pem.tmp" && \
			chmod 0600 "$$HOME/.config/authelia/oidc-private.pem.tmp" && \
			mv "$$HOME/.config/authelia/oidc-private.pem.tmp" "$$HOME/.config/authelia/oidc-private.pem"; \
		fi && chmod 0600 "$$HOME/.config/authelia/oidc-private.pem" && \
		domain=$$(sed -n 's/^CADDY_DOMAIN=//p' "$$HOME/.config/authelia/.authelia.env") && \
		case "$$domain" in ""|*[!A-Za-z0-9.-]*) echo "Invalid CADDY_DOMAIN in ~/.config/authelia/.authelia.env"; exit 1 ;; esac && \
		case "$$domain" in *.*) ;; *) echo "CADDY_DOMAIN must contain a dot"; exit 1 ;; esac && \
		install -m 0644 /tmp/authelia.container /tmp/authelia-data.volume /tmp/authelia-lldap.network "$$HOME/.config/containers/systemd/" && \
		sed "s/__CADDY_DOMAIN__/$$domain/g" /tmp/configuration.yml > /tmp/authelia-configuration.yml && \
		install -m 0644 /tmp/authelia-configuration.yml "$$HOME/.config/authelia/configuration.yml" && \
		install -m 0755 /tmp/backup.sh "$$HOME/.local/bin/authelia-backup.sh" && \
		rm -f /tmp/authelia.container /tmp/authelia-data.volume /tmp/authelia-lldap.network /tmp/configuration.yml /tmp/authelia-configuration.yml /tmp/backup.sh && \
		podman pull ghcr.io/authelia/authelia:4.39.28 && \
		podman run --rm --userns=keep-id --user 1000:1000 \
			--env-file "$$HOME/.config/authelia/.authelia.env" \
			--env X_AUTHELIA_CONFIG_FILTERS=template \
			--volume "$$HOME/.config/authelia:/config:ro,Z" \
			ghcr.io/authelia/authelia:4.39.28 \
			authelia config validate --config /config/configuration.yml && \
		systemctl --user daemon-reload && \
		if systemctl --user is-active --quiet authelia.service; then \
			systemctl --user restart authelia.service; \
		else \
			systemctl --user start authelia.service; \
		fi && { \
		ready=0; attempt=0; \
		while [ "$$attempt" -lt 30 ]; do \
			if curl --fail --silent --max-time 2 http://10.89.2.1:19091/api/health >/dev/null; then ready=1; break; fi; \
			attempt=$$((attempt + 1)); sleep 1; \
		done; \
		if [ "$$ready" -ne 1 ]; then \
			echo "Authelia health check failed after 30 seconds." >&2; \
			systemctl --user status authelia.service --no-pager; \
			exit 1; \
		fi; \
		}'
	$(MAKE) caddy-reload

# Apply Authelia and Caddy configuration for Prowlarr forward authentication.
prowlarr-authelia: authelia

authelia-env: authelia-secret-check
	@test -s ./authelia/.authelia.env || { echo "Missing ./authelia/.authelia.env (copy .authelia.env.example and set the domain and secrets)"; exit 1; }
	@grep -q '^CADDY_DOMAIN=.' ./authelia/.authelia.env || { echo "Set CADDY_DOMAIN in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_IDENTITY_VALIDATION_RESET_PASSWORD_JWT_SECRET=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_IDENTITY_VALIDATION_RESET_PASSWORD_JWT_SECRET in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_SESSION_SECRET=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_SESSION_SECRET in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_STORAGE_ENCRYPTION_KEY=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_STORAGE_ENCRYPTION_KEY in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET in ./authelia/.authelia.env"; exit 1; }
	@! grep -q '^AUTHELIA_OIDC_MEALIE_CLIENT_SECRET_HASH=' ./authelia/.authelia.env || { echo "Remove AUTHELIA_OIDC_MEALIE_CLIENT_SECRET_HASH from ./authelia/.authelia.env; the hash belongs in ./authelia/.mealie-client-secret.hash"; exit 1; }
	@grep -q '^AUTHELIA_AUTHENTICATION_BACKEND_LDAP_BASE_DN=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_AUTHENTICATION_BACKEND_LDAP_BASE_DN in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_AUTHENTICATION_BACKEND_LDAP_USER=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_AUTHENTICATION_BACKEND_LDAP_USER in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_AUTHENTICATION_BACKEND_LDAP_PASSWORD=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_AUTHENTICATION_BACKEND_LDAP_PASSWORD in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_NOTIFIER_SMTP_ADDRESS=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_NOTIFIER_SMTP_ADDRESS in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_NOTIFIER_SMTP_USERNAME=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_NOTIFIER_SMTP_USERNAME in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_NOTIFIER_SMTP_PASSWORD=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_NOTIFIER_SMTP_PASSWORD in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_NOTIFIER_SMTP_SENDER=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_NOTIFIER_SMTP_SENDER in ./authelia/.authelia.env"; exit 1; }
	@grep -q '^AUTHELIA_NOTIFIER_SMTP_STARTUP_CHECK_ADDRESS=.' ./authelia/.authelia.env || { echo "Set AUTHELIA_NOTIFIER_SMTP_STARTUP_CHECK_ADDRESS in ./authelia/.authelia.env"; exit 1; }
	@! grep -q '^AUTHELIA_JWT_SECRET=' ./authelia/.authelia.env || { echo "Rename AUTHELIA_JWT_SECRET to AUTHELIA_IDENTITY_VALIDATION_RESET_PASSWORD_JWT_SECRET"; exit 1; }
	@! grep -q 'REPLACE_ME' ./authelia/.authelia.env || { echo "Replace all REPLACE_ME values in ./authelia/.authelia.env"; exit 1; }
	@test -s ./authelia/.immich-client-secret.hash || { echo "Save the generated Immich OIDC client hash to ./authelia/.immich-client-secret.hash"; exit 1; }
	@LC_ALL=C awk 'NR > 1 { invalid = 1 } NR == 1 { if ($$0 !~ /^\$$pbkdf2-sha512\$$[0-9]+\$$[A-Za-z0-9.\/]+\$$[A-Za-z0-9.\/]+$$/) invalid = 1; n = split($$0, parts, "\\$$"); if (n != 5 || length(parts[4]) != 22 || length(parts[5]) != 86) invalid = 1 } END { if (NR != 1 || invalid) exit 1 }' ./authelia/.immich-client-secret.hash || { echo "Invalid Immich OIDC client hash: expected one unwrapped PBKDF2-SHA512 digest with a 22-character salt and 86-character derived key; regenerate it and copy the complete Digest value."; exit 1; }
	@test -s ./authelia/.databasement-client-secret.hash || { echo "Save the generated Databasement OIDC client hash to ./authelia/.databasement-client-secret.hash"; exit 1; }
	@LC_ALL=C awk 'NR > 1 { invalid = 1 } NR == 1 { if ($$0 !~ /^\$$pbkdf2-sha512\$$[0-9]+\$$[A-Za-z0-9.\/]+\$$[A-Za-z0-9.\/]+$$/) invalid = 1; n = split($$0, parts, "\\$$"); if (n != 5 || length(parts[4]) != 22 || length(parts[5]) != 86) invalid = 1 } END { if (NR != 1 || invalid) exit 1 }' ./authelia/.databasement-client-secret.hash || { echo "Invalid Databasement OIDC client hash: expected one unwrapped PBKDF2-SHA512 digest with a 22-character salt and 86-character derived key; regenerate it and copy the complete Digest value."; exit 1; }
	@chmod 600 ./authelia/.authelia.env ./authelia/.mealie-client-secret.hash ./authelia/.immich-client-secret.hash ./authelia/.databasement-client-secret.hash
	@set -eu; \
	host=$(AUTHELIA_HOST); \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.authelia-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./authelia/.authelia.env ./authelia/.mealie-client-secret.hash ./authelia/.immich-client-secret.hash ./authelia/.databasement-client-secret.hash "$$host:$$stage/"; \
	ssh "$$host" "install -d -m 0700 \"\$$HOME/.config/authelia\" && \
		install -m 0600 \"$$stage/.authelia.env\" \"\$$HOME/.config/authelia/.authelia.env\" && \
		install -m 0600 \"$$stage/.mealie-client-secret.hash\" \"\$$HOME/.config/authelia/mealie-client-secret.hash\" && \
		install -m 0600 \"$$stage/.immich-client-secret.hash\" \"\$$HOME/.config/authelia/immich-client-secret.hash\" && \
		install -m 0600 \"$$stage/.databasement-client-secret.hash\" \"\$$HOME/.config/authelia/databasement-client-secret.hash\""
	@echo "Installed Authelia, Mealie, Immich, and Databasement OIDC secrets under ~/.config/authelia with mode 0600."

authelia-secret-check:
	@test -s ./authelia/.mealie-client-secret.hash || { echo "Save the generated Mealie OIDC client hash to ./authelia/.mealie-client-secret.hash"; exit 1; }
	@LC_ALL=C awk 'NR > 1 { invalid = 1 } NR == 1 { if ($$0 !~ /^\$$pbkdf2-sha512\$$[0-9]+\$$[A-Za-z0-9.\/]+\$$[A-Za-z0-9.\/]+$$/) invalid = 1; n = split($$0, parts, "\\$$"); if (n != 5 || length(parts[4]) != 22 || length(parts[5]) != 86) invalid = 1 } END { if (NR != 1 || invalid) exit 1 }' ./authelia/.mealie-client-secret.hash || { echo "Invalid Mealie OIDC client hash: expected one unwrapped PBKDF2-SHA512 digest with a 22-character salt and 86-character derived key; regenerate it and copy the complete Digest value."; exit 1; }
	@test -s ./authelia/.immich-client-secret.hash || { echo "Save the generated Immich OIDC client hash to ./authelia/.immich-client-secret.hash"; exit 1; }
	@LC_ALL=C awk 'NR > 1 { invalid = 1 } NR == 1 { if ($$0 !~ /^\$$pbkdf2-sha512\$$[0-9]+\$$[A-Za-z0-9.\/]+\$$[A-Za-z0-9.\/]+$$/) invalid = 1; n = split($$0, parts, "\\$$"); if (n != 5 || length(parts[4]) != 22 || length(parts[5]) != 86) invalid = 1 } END { if (NR != 1 || invalid) exit 1 }' ./authelia/.immich-client-secret.hash || { echo "Invalid Immich OIDC client hash: expected one unwrapped PBKDF2-SHA512 digest with a 22-character salt and 86-character derived key; regenerate it and copy the complete Digest value."; exit 1; }
	@test -s ./authelia/.databasement-client-secret.hash || { echo "Save the generated Databasement OIDC client hash to ./authelia/.databasement-client-secret.hash"; exit 1; }
	@LC_ALL=C awk 'NR > 1 { invalid = 1 } NR == 1 { if ($$0 !~ /^\$$pbkdf2-sha512\$$[0-9]+\$$[A-Za-z0-9.\/]+\$$[A-Za-z0-9.\/]+$$/) invalid = 1; n = split($$0, parts, "\\$$"); if (n != 5 || length(parts[4]) != 22 || length(parts[5]) != 86) invalid = 1 } END { if (NR != 1 || invalid) exit 1 }' ./authelia/.databasement-client-secret.hash || { echo "Invalid Databasement OIDC client hash: expected one unwrapped PBKDF2-SHA512 digest with a 22-character salt and 86-character derived key; regenerate it and copy the complete Digest value."; exit 1; }

authelia-validate:
	ssh $(AUTHELIA_HOST) '\
		podman run --rm --userns=keep-id --user 1000:1000 \
			--env-file "$$HOME/.config/authelia/.authelia.env" \
			--env X_AUTHELIA_CONFIG_FILTERS=template \
			--volume "$$HOME/.config/authelia:/config:ro,Z" \
			ghcr.io/authelia/authelia:4.39.28 \
			authelia config validate --config /config/configuration.yml'

authelia-status:
	ssh $(AUTHELIA_HOST) '\
		systemctl --user status authelia.service --no-pager && \
		podman ps --filter name=authelia && \
		curl --fail --silent --show-error http://10.89.2.1:19091/api/health >/dev/null && \
		echo "Authelia health endpoint is reachable on the Caddy network gateway."'

authelia-down:
	ssh $(AUTHELIA_HOST) 'systemctl --user stop authelia.service'

authelia-backup:
	ssh $(AUTHELIA_HOST) '$$HOME/.local/bin/authelia-backup.sh'

# =============================================================================
# Services - Applications
# =============================================================================

# Deploy or update Vaultwarden's rootless Podman Quadlet units.
VAULTWARDEN_UNITS := vaultwarden.container vaultwarden-data.volume
VAULTWARDEN_BACKUP_UNITS := vaultwarden-backup.service vaultwarden-backup.timer
VAULTWARDEN_HOST := william@192.168.0.129
VAULTWARDEN_BACKUP_DIR := /mnt/storage-box-1/backups/vaultwarden

vaultwarden:
	scp $(addprefix ./vaultwarden/,$(VAULTWARDEN_UNITS)) \
		./vaultwarden/scripts/backup.sh ./vaultwarden/scripts/restore.sh \
		$(addprefix ./vaultwarden/scripts/,$(VAULTWARDEN_BACKUP_UNITS)) $(VAULTWARDEN_HOST):/tmp/
	ssh -t $(VAULTWARDEN_HOST) 'set -eu; \
		test -s ~/.config/vaultwarden/vaultwarden.env || { echo "Missing ~/.config/vaultwarden/vaultwarden.env; run make vaultwarden-env first"; exit 1; }; \
		install -d -m 0700 ~/.config/containers/systemd ~/.config/systemd/user ~/.local/bin; \
		install -m 0644 /tmp/vaultwarden.container ~/.config/containers/systemd/vaultwarden.container; \
		install -m 0644 /tmp/vaultwarden-data.volume ~/.config/containers/systemd/vaultwarden-data.volume; \
		install -m 0755 /tmp/backup.sh ~/.local/bin/vaultwarden-backup.sh; \
		install -m 0755 /tmp/restore.sh ~/.local/bin/vaultwarden-restore.sh; \
		install -m 0644 /tmp/vaultwarden-backup.service ~/.config/systemd/user/vaultwarden-backup.service; \
		install -m 0644 /tmp/vaultwarden-backup.timer ~/.config/systemd/user/vaultwarden-backup.timer; \
		systemctl --user daemon-reload; \
		systemctl --user restart vaultwarden.service; \
		systemctl --user enable --now vaultwarden-backup.timer; \
		systemctl --user status vaultwarden.service vaultwarden-backup.timer --no-pager; \
		rm -f /tmp/vaultwarden.container /tmp/vaultwarden-data.volume /tmp/backup.sh /tmp/restore.sh /tmp/vaultwarden-backup.service /tmp/vaultwarden-backup.timer'

vaultwarden-env:
	@test -s ./vaultwarden/.vaultwarden.env || { echo "Missing ./vaultwarden/.vaultwarden.env (see .vaultwarden.env.example)"; exit 1; }
	@chmod 600 ./vaultwarden/.vaultwarden.env
	@set -eu; \
	host="$(VAULTWARDEN_HOST)"; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.vaultwarden-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./vaultwarden/.vaultwarden.env "$$host:$$stage/vaultwarden.env"; \
	ssh "$$host" "install -d -m 0700 ~/.config/vaultwarden && \
		install -m 0600 '$$stage/vaultwarden.env' ~/.config/vaultwarden/vaultwarden.env"

vaultwarden-backup-install:
	scp ./vaultwarden/scripts/backup.sh ./vaultwarden/scripts/restore.sh \
		$(addprefix ./vaultwarden/scripts/,$(VAULTWARDEN_BACKUP_UNITS)) $(VAULTWARDEN_HOST):/tmp/
	ssh -t $(VAULTWARDEN_HOST) 'mountpoint -q /mnt/storage-box-1 && \
		mkdir -p /mnt/storage-box-1/backups/vaultwarden && \
		test -w /mnt/storage-box-1/backups/vaultwarden && \
		install -d -m 0700 ~/.local/bin ~/.config/systemd/user && \
		install -m 0755 /tmp/backup.sh ~/.local/bin/vaultwarden-backup.sh && \
		install -m 0755 /tmp/restore.sh ~/.local/bin/vaultwarden-restore.sh && \
		install -m 0644 /tmp/vaultwarden-backup.service ~/.config/systemd/user/vaultwarden-backup.service && \
		install -m 0644 /tmp/vaultwarden-backup.timer ~/.config/systemd/user/vaultwarden-backup.timer && \
		systemctl --user daemon-reload && systemctl --user enable --now vaultwarden-backup.timer && \
		rm -f /tmp/backup.sh /tmp/restore.sh /tmp/vaultwarden-backup.service /tmp/vaultwarden-backup.timer'

vaultwarden-backup:
	ssh $(VAULTWARDEN_HOST) 'systemctl --user start vaultwarden-backup.service'

vaultwarden-backup-list:
	ssh $(VAULTWARDEN_HOST) 'ls -lht $(VAULTWARDEN_BACKUP_DIR)/vaultwarden-backup-*.tar.gz 2>/dev/null | head -10 || echo "No backups found"'

vaultwarden-restore:
	@test -n "$(BACKUP)" || { echo "Usage: make vaultwarden-restore BACKUP=vaultwarden-backup-YYYYMMDD-HHMMSS.tar.gz"; exit 1; }
	ssh -t $(VAULTWARDEN_HOST) "~/.local/bin/vaultwarden-restore.sh '$(VAULTWARDEN_BACKUP_DIR)/$(BACKUP)'"

# Discord bot - stage the Quadlet first; the explicit cutover target removes Swarm.
REDBOT_HOST := william@192.168.0.129
REDBOT_UNITS := redbot.container redbot-data.volume

redbot:
	scp $(addprefix ./redbot/,$(REDBOT_UNITS)) \
		./redbot/redbot.container.d/10-autostart.conf $(REDBOT_HOST):/tmp/
	ssh -t $(REDBOT_HOST) '\
		test -s "$$HOME/.config/redbot/redbot.env" || { echo "Missing ~/.config/redbot/redbot.env; run make redbot-env first"; exit 1; }; \
		test -d /media/sambashare/music/localtracks && test -r /media/sambashare/music/localtracks || { echo "Missing or unreadable /media/sambashare/music/localtracks"; exit 1; }; \
		install -d -m 0700 "$$HOME/.config/containers/systemd" && \
		install -m 0644 /tmp/redbot.container /tmp/redbot-data.volume "$$HOME/.config/containers/systemd/" && \
		rm -f /tmp/redbot.container /tmp/redbot-data.volume && \
		podman pull docker.io/phasecorex/red-discordbot && \
		systemctl --user daemon-reload && \
		systemctl --user cat redbot.service >/dev/null'
	@set -eu; \
	services=$$($(DOCKER) service ls --filter label=com.docker.stack.namespace=redbot -q); \
	volume_state=$$(ssh "$(REDBOT_HOST)" 'if podman volume exists redbot-data; then echo yes; else echo no; fi'); \
	if [ -n "$$services" ]; then \
		echo "Redbot Quadlet is staged. Swarm is still running; verify the unit, then run make redbot-swarm-remove to cut over."; \
	elif [ "$$volume_state" = yes ]; then \
		ssh "$(REDBOT_HOST)" 'if [ ! -f "$$HOME/.config/containers/systemd/redbot.container.d/10-autostart.conf" ]; then \
			install -d -m 0700 "$$HOME/.config/containers/systemd/redbot.container.d" && \
			install -m 0644 /tmp/10-autostart.conf "$$HOME/.config/containers/systemd/redbot.container.d/10-autostart.conf"; \
			fi && \
			rm -f /tmp/10-autostart.conf && \
			systemctl --user daemon-reload && \
			systemctl --user restart redbot.service && \
			systemctl --user status redbot.service --no-pager'; \
	else \
		echo "Redbot Quadlet is staged. Run make redbot-swarm-remove to migrate the Swarm data and start the user service."; \
	fi

redbot-env:
	@test -s ./redbot/.redbot.env || { echo "Missing ./redbot/.redbot.env (copy .redbot.env.example and set TOKEN)"; exit 1; }
	@grep -Eq '^TOKEN=.' ./redbot/.redbot.env || { echo "redbot/.redbot.env must contain a non-empty TOKEN"; exit 1; }
	@chmod 600 ./redbot/.redbot.env
	@set -eu; \
	host="$(REDBOT_HOST)"; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.redbot-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./redbot/.redbot.env "$$host:$$stage/redbot.env"; \
	ssh "$$host" "install -d -m 0700 \"\$$HOME/.config/redbot\" && \
		install -m 0600 \"$$stage/redbot.env\" \"\$$HOME/.config/redbot/redbot.env\""
	@echo "Uploaded Redbot token to ~/.config/redbot/redbot.env"

redbot-swarm-remove: redbot
	bash ./scripts/migrate-redbot-volume.sh
	ssh "$(REDBOT_HOST)" 'podman volume exists redbot-data && \
		if [ ! -f "$$HOME/.config/containers/systemd/redbot.container.d/10-autostart.conf" ]; then \
			install -d -m 0700 "$$HOME/.config/containers/systemd/redbot.container.d" && \
			install -m 0644 /tmp/10-autostart.conf "$$HOME/.config/containers/systemd/redbot.container.d/10-autostart.conf"; \
		fi && \
		rm -f /tmp/10-autostart.conf && \
		systemctl --user daemon-reload && \
		systemctl --user start redbot.service && \
		systemctl --user status redbot.service --no-pager'

redbot-down:
	ssh $(REDBOT_HOST) 'systemctl --user stop redbot.service'

redbot-status:
	ssh $(REDBOT_HOST) 'systemctl --user show redbot.service --property=LoadState,ActiveState,SubState --no-pager && podman ps --filter name=redbot'
	$(DOCKER) service ls --filter label=com.docker.stack.namespace=redbot

redbot-playlist-sync-install:

	

# File sharing
COPYPARTY_HOST := william@192.168.0.129

copyparty:
	scp ./copyparty/copyparty.container ./copyparty/copyparty.conf $(COPYPARTY_HOST):/tmp/
	ssh -t $(COPYPARTY_HOST) 'set -eu; \
		install -d -m 0700 ~/.config/copyparty ~/.config/containers/systemd; \
		install -m 0644 /tmp/copyparty.container ~/.config/containers/systemd/copyparty.container; \
		install -m 0600 /tmp/copyparty.conf ~/.config/copyparty/copyparty.conf; \
		rm -f /tmp/copyparty.container /tmp/copyparty.conf; \
		systemctl --user daemon-reload'
	$(DOCKER) stack rm copyparty || true
	ssh -t $(COPYPARTY_HOST) '\
		systemctl --user restart copyparty.service; \
		systemctl --user status copyparty.service --no-pager'

# =============================================================================
# Services
# =============================================================================

# Rootless Podman Quadlets sharing Gluetun's network namespace.
gluetun-qb: gluetun-qb-up

gluetun-qb-up:
	scp ./gluetun-qb/gluetun.container ./gluetun-qb/qbittorrent.container \
		./gluetun-qb/prowlarr.container ./gluetun-qb/flaresolverr.container \
		./gluetun-qb/gluetun-qb-vpn-monitor.sh \
		./gluetun-qb/gluetun-qb-vpn-monitor.service \
		./gluetun-qb/gluetun-qb-vpn-monitor.timer \
		william@192.168.0.129:/tmp/
	ssh william@192.168.0.129 '\
		test -s "$$HOME/.config/gluetun-qb/.env" || { echo "Missing ~/.config/gluetun-qb/.env - run make gluetun-qb-env first"; exit 1; }; \
		test -s "$$HOME/.config/gluetun-qb/.uptime-kuma-push.env" || { echo "Missing ~/.config/gluetun-qb/.uptime-kuma-push.env - run make gluetun-qb-monitor-env first"; exit 1; }; \
		install -d -m 0700 "$$HOME/.config/containers/systemd" \
			"$$HOME/.config/systemd/user" "$$HOME/.local/libexec" && \
		install -m 0644 /tmp/gluetun.container /tmp/qbittorrent.container \
			/tmp/prowlarr.container /tmp/flaresolverr.container \
			"$$HOME/.config/containers/systemd/" && \
		install -m 0644 /tmp/gluetun-qb-vpn-monitor.service \
			/tmp/gluetun-qb-vpn-monitor.timer "$$HOME/.config/systemd/user/" && \
		install -m 0755 /tmp/gluetun-qb-vpn-monitor.sh \
			"$$HOME/.local/libexec/gluetun-qb-vpn-monitor.sh" && \
		rm -f /tmp/gluetun.container /tmp/qbittorrent.container \
			/tmp/prowlarr.container /tmp/flaresolverr.container \
			/tmp/gluetun-qb-vpn-monitor.sh /tmp/gluetun-qb-vpn-monitor.service \
			/tmp/gluetun-qb-vpn-monitor.timer && \
		podman pull docker.io/curlimages/curl:latest && \
		systemctl --user daemon-reload && \
		if ! systemctl --user restart gluetun.service; then \
			echo "Gluetun failed to restart; recent unit diagnostics:"; \
			systemctl --user status gluetun.service --no-pager || true; \
			journalctl --user -u gluetun.service -n 80 --no-pager || true; \
			exit 1; \
		fi && \
		if ! systemctl --user start qbittorrent.service prowlarr.service \
			flaresolverr.service; then \
			echo "One or more Gluetun app services failed to start; recent unit diagnostics:"; \
			systemctl --user status qbittorrent.service prowlarr.service \
				flaresolverr.service --no-pager || true; \
			journalctl --user -u qbittorrent.service -u prowlarr.service \
				-u flaresolverr.service -n 80 --no-pager || true; \
			exit 1; \
		fi && \
		systemctl --user enable --now gluetun-qb-vpn-monitor.timer'

gluetun-qb-down:
	ssh william@192.168.0.129 '\
		if systemctl --user cat gluetun-qb-vpn-monitor.timer >/dev/null 2>&1; then \
			systemctl --user disable --now gluetun-qb-vpn-monitor.timer; \
		fi && \
		systemctl --user stop flaresolverr.service prowlarr.service \
			qbittorrent.service gluetun.service'

gluetun-qb-status:
	ssh william@192.168.0.129 '\
		systemctl --user status gluetun-qb-vpn-monitor.timer --no-pager; \
		systemctl --user status gluetun-qb-vpn-monitor.service --no-pager; \
		systemctl --user status gluetun.service qbittorrent.service \
			prowlarr.service flaresolverr.service --no-pager; \
		podman ps --filter name=gluetun_mullvad --filter name=qbittorrent \
			--filter name=prowlarr --filter name=flaresolverr'

gluetun-qb-env:
	@test -s ./gluetun-qb/.env || { echo "Missing gluetun-qb/.env (copy .env.example and add Mullvad WireGuard credentials)"; exit 1; }
	@chmod 600 ./gluetun-qb/.env
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.gluetun-qb-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./gluetun-qb/.env "$$host:$$stage/.env"; \
	ssh "$$host" "install -d -m 0700 \"\$$HOME/.config/gluetun-qb\" && \
		install -m 0600 \"$$stage/.env\" \"\$$HOME/.config/gluetun-qb/.env\""
	@echo "Uploaded rootless Gluetun credentials to ~/.config/gluetun-qb/.env"

gluetun-qb-monitor-env:
	@test -s ./gluetun-qb/.uptime-kuma-push.env || { echo "Missing gluetun-qb/.uptime-kuma-push.env (copy .uptime-kuma-push.env.example and add the Push monitor URL)"; exit 1; }
	@chmod 600 ./gluetun-qb/.uptime-kuma-push.env
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.gluetun-qb-monitor-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./gluetun-qb/.uptime-kuma-push.env "$$host:$$stage/.uptime-kuma-push.env"; \
	ssh "$$host" "install -d -m 0700 \"\$$HOME/.config/gluetun-qb\" && \
		install -m 0600 \"$$stage/.uptime-kuma-push.env\" \"\$$HOME/.config/gluetun-qb/.uptime-kuma-push.env\""
	@echo "Uploaded Uptime Kuma Push URL to ~/.config/gluetun-qb/.uptime-kuma-push.env"

# =============================================================================
# Backup Management
# =============================================================================

homeassistant:
	@test -s ./authelia/.authelia.env || { echo "Missing ./authelia/.authelia.env - set CADDY_DOMAIN before deploying Home Assistant"; exit 1; }
	@set -eu; \
	domain=$$(sed -n 's/^CADDY_DOMAIN=//p' ./authelia/.authelia.env); \
	case "$$domain" in ""|*[!A-Za-z0-9.-]*) echo "Invalid CADDY_DOMAIN in ./authelia/.authelia.env"; exit 1 ;; esac; \
	case "$$domain" in *.*) ;; *) echo "CADDY_DOMAIN must contain a dot"; exit 1 ;; esac; \
	sed "s/__CADDY_DOMAIN__/$$domain/g" ./homeassistant/configuration.yaml > /tmp/homeassistant-configuration.yaml; \
	sed "s/__CADDY_DOMAIN__/$$domain/g" ./homeassistant/homeassistant.container > /tmp/homeassistant.container; \
	scp /tmp/homeassistant.container ./homeassistant/homeassistant-config.volume /tmp/homeassistant-configuration.yaml \
		william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo podman exec homeassistant test -f /config/custom_components/auth_oidc/manifest.json || { echo "Install OpenID Connect from HACS and restart Home Assistant before deploying this configuration"; exit 1; }; \
		sudo install -Dm644 /tmp/homeassistant-configuration.yaml /etc/homeassistant/configuration.yaml && \
		sudo install -Dm644 /tmp/homeassistant.container /etc/containers/systemd/homeassistant.container && \
		sudo install -Dm644 /tmp/homeassistant-config.volume /etc/containers/systemd/homeassistant-config.volume && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart homeassistant.service && \
		sudo systemctl status homeassistant.service --no-pager && \
		rm -f /tmp/homeassistant-configuration.yaml /tmp/homeassistant.container \
	'
	@rm -f /tmp/homeassistant-configuration.yaml /tmp/homeassistant.container

coredns:
	scp ./coredns/podman-dns.network \
		./coredns/coredns.container \
		./coredns/Corefile \
		./coredns/zones/wolke-lab.duckdns.org.zone \
		william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo install -Dm644 /tmp/podman-dns.network /etc/containers/systemd/podman-dns.network && \
		sudo install -Dm644 /tmp/coredns.container /etc/containers/systemd/coredns.container && \
		sudo install -Dm644 /tmp/Corefile /etc/coredns/Corefile && \
		sudo install -Dm644 /tmp/wolke-lab.duckdns.org.zone /etc/coredns/zones/wolke-lab.duckdns.org.zone && \
		sudo systemctl daemon-reload && \
		sudo systemctl start podman-dns-network.service && \
		sudo systemctl restart coredns.service && \
		sudo podman network inspect podman-dns && \
		sudo systemctl status coredns.service --no-pager \
	'

# =============================================================================
# Immich (Podman Quadlet)
# =============================================================================

IMMICH_UNITS := immich.network immich-postgres.volume immich-model-cache.volume \
	immich-valkey.container immich-postgres.container \
	immich-machine-learning.container immich-server.container
IMMICH_STATIC_UNITS := $(filter-out immich-server.container,$(IMMICH_UNITS))
IMMICH_SERVICES := immich-valkey.service immich-postgres.service \
	immich-machine-learning.service immich-server.service

immich:
	@set -eu; \
	domain=$$(sed -n 's/^CADDY_DOMAIN=//p' ./authelia/.authelia.env); \
	case "$$domain" in ""|*[!A-Za-z0-9.-]*) echo "Invalid or missing CADDY_DOMAIN in ./authelia/.authelia.env"; exit 1 ;; esac; \
	sed "s/__CADDY_DOMAIN__/$$domain/g" ./immich/immich-server.container > /tmp/immich-server.container
	scp $(addprefix ./immich/,$(IMMICH_STATIC_UNITS)) /tmp/immich-server.container william@192.168.0.129:/tmp/
	rm -f /tmp/immich-server.container
	ssh -t william@192.168.0.129 '\
		sudo test -s /etc/immich/.immich.env || { echo "Missing /etc/immich/.immich.env - run make immich-env first"; exit 1; } && \
		sudo mkdir -p /etc/containers/systemd /mnt/storage-box-1/immich && \
		for f in $(IMMICH_UNITS); do sudo install -Dm644 /tmp/$$f /etc/containers/systemd/$$f && rm -f /tmp/$$f; done && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart immich-network.service && \
		sudo systemctl restart immich-valkey.service immich-postgres.service && \
		sudo systemctl restart immich-machine-learning.service immich-server.service && \
		sudo systemctl status $(IMMICH_SERVICES) --no-pager \
	'

immich-env:
	@test -s ./immich/.immich.env || { echo "Missing or empty immich/.immich.env (see .immich.env.example)"; exit 1; }
	@chmod 600 ./immich/.immich.env
	@. ./immich/.immich.env; \
		[ -n "$$DB_PASSWORD" ] && [ "$$DB_PASSWORD" = "$$POSTGRES_PASSWORD" ] || \
		{ echo "DB_PASSWORD and POSTGRES_PASSWORD must be set and identical"; exit 1; }
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.immich-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./immich/.immich.env "$$host:$$stage/.immich.env"; \
	ssh -t "$$host" "sudo install -d -m 0755 /etc/immich && \
		sudo install -o root -g root -m 0600 \
		'$$stage/.immich.env' /etc/immich/.immich.env"
	@echo "Uploaded /etc/immich/.immich.env"
	@echo "Run 'make immich' to recreate the containers with the new values."

immich-pull:
	ssh -t william@192.168.0.129 '\
		for f in $(filter %.container,$(IMMICH_UNITS)); do \
			img=$$(grep -m1 "^Image=" /etc/containers/systemd/$$f | cut -d= -f2-); \
			echo "Pulling $$img"; sudo podman pull "$$img"; \
		done \
	'

immich-status:
	ssh -t william@192.168.0.129 'sudo systemctl status $(IMMICH_SERVICES) --no-pager; sudo podman ps --filter name=immich'

immich-gpu-info:
	ssh -t william@192.168.0.129 '\
		ls -l /dev/dri /dev/kfd; \
		echo "gfx_target_version (e.g. 110003 = gfx1103):"; \
		grep -h gfx_target_version /sys/class/kfd/kfd/topology/nodes/*/properties | grep -v " 0$$"; \
		sudo podman exec immich-server ls -l /dev/dri 2>/dev/null || true \
	'

FILTER ?= unsupported|error|failed

podman-troubleshoot:
	ssh -t william@192.168.0.129 '\
		podman --version; \
		sudo /usr/lib/systemd/system-generators/podman-system-generator --dryrun 2>&1 \
		| grep -Ei -C 5 "$(FILTER)" \
	'
# Keep backups location updated with script
podman-volume-backup-install:
	@echo "Installing nightly Podman volume backup..."
	scp ./scripts/backup-podman-volumes.sh \
		./backups/podman-volume-backup.service \
		./backups/podman-volume-backup.timer \
		william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo install -Dm755 /tmp/backup-podman-volumes.sh /usr/local/sbin/backup-podman-volumes.sh && \
		sudo install -Dm644 /tmp/podman-volume-backup.service /etc/systemd/system/podman-volume-backup.service && \
		sudo install -Dm644 /tmp/podman-volume-backup.timer /etc/systemd/system/podman-volume-backup.timer && \
		sudo install -d -m700 /mnt/storage-box-1/backups/podman-volumes && \
		sudo podman info >/dev/null && \
		sudo systemctl daemon-reload && \
		sudo systemctl enable --now podman-volume-backup.timer && \
		sudo systemctl restart podman-volume-backup.timer && \
		sudo systemctl status podman-volume-backup.timer --no-pager \
	'
MEALIE_UNITS := mealie.container mealie-data.volume
MEALIE_HOST := william@192.168.0.129

mealie:
	@set -eu; \
	test -s ./authelia/.authelia.env || { echo "Missing ./authelia/.authelia.env - set CADDY_DOMAIN before deploying Mealie"; exit 1; }; \
	domain=$$(sed -n 's/^CADDY_DOMAIN=//p' ./authelia/.authelia.env); \
	case "$$domain" in ""|*[!A-Za-z0-9.-]*) echo "Invalid CADDY_DOMAIN in ./authelia/.authelia.env"; exit 1 ;; esac; \
	case "$$domain" in *.*) ;; *) echo "CADDY_DOMAIN must contain a dot"; exit 1 ;; esac; \
	sed "s/__CADDY_DOMAIN__/$$domain/g" ./mealie/mealie.container > /tmp/mealie.container; \
	trap 'rm -f /tmp/mealie.container' EXIT; \
	scp /tmp/mealie.container ./mealie/mealie-data.volume $(MEALIE_HOST):/tmp/; \
	ssh -t $(MEALIE_HOST) '\
		test -s "$$HOME/.config/mealie/.mealie.env" || { echo "Missing ~/.config/mealie/.mealie.env - run make mealie-env first"; exit 1; } && \
		podman volume inspect mealie-data >/dev/null || { echo "Missing rootless mealie-data volume"; exit 1; }; \
		sudo systemctl disable --now mealie.service 2>/dev/null || true; \
		sudo rm -f /etc/containers/systemd/mealie.container /etc/containers/systemd/mealie-data.volume && \
		install -d -m 0700 "$$HOME/.config/containers/systemd" && \
		for f in $(MEALIE_UNITS); do install -m 0644 /tmp/$$f "$$HOME/.config/containers/systemd/$$f" && rm -f /tmp/$$f; done && \
		sudo systemctl daemon-reload && \
		sudo loginctl enable-linger william && \
		systemctl --user daemon-reload && \
		systemctl --user start mealie.service && \
		systemctl --user status mealie.service --no-pager \
	'
	$(MAKE) caddy-reload

mealie-env:
	@test -s ./mealie/.mealie.env || { echo "Missing ./mealie/.mealie.env - copy .mealie.env.example and configure OIDC"; exit 1; }
	@test -s ./authelia/.authelia.env || { echo "Missing ./authelia/.authelia.env - configure CADDY_DOMAIN first"; exit 1; }
	@grep -q '^OIDC_AUTH_ENABLED=true$$' ./mealie/.mealie.env || { echo "Enable OIDC_AUTH_ENABLED in ./mealie/.mealie.env"; exit 1; }
	@grep -q '^OIDC_SIGNUP_ENABLED=true$$' ./mealie/.mealie.env || { echo "Enable OIDC_SIGNUP_ENABLED in ./mealie/.mealie.env"; exit 1; }
	@grep -q '^OIDC_AUTO_REDIRECT=false$$' ./mealie/.mealie.env || { echo "Set OIDC_AUTO_REDIRECT=false to preserve the local login option"; exit 1; }
	@grep -q '^OIDC_CLIENT_ID=mealie$$' ./mealie/.mealie.env || { echo "Set OIDC_CLIENT_ID=mealie in ./mealie/.mealie.env"; exit 1; }
	@grep -q '^OIDC_CLIENT_SECRET=.' ./mealie/.mealie.env || { echo "Set OIDC_CLIENT_SECRET in ./mealie/.mealie.env"; exit 1; }
	@grep -q '^OIDC_USER_GROUP=.' ./mealie/.mealie.env || { echo "Set OIDC_USER_GROUP in ./mealie/.mealie.env"; exit 1; }
	@grep -q '^OIDC_ADMIN_GROUP=.' ./mealie/.mealie.env || { echo "Set OIDC_ADMIN_GROUP in ./mealie/.mealie.env"; exit 1; }
	@grep -q '^OIDC_GROUPS_CLAIM=groups$$' ./mealie/.mealie.env || { echo "Set OIDC_GROUPS_CLAIM=groups in ./mealie/.mealie.env"; exit 1; }
	@set -eu; \
	domain=$$(sed -n 's/^CADDY_DOMAIN=//p' ./authelia/.authelia.env); \
	case "$$domain" in ""|*[!A-Za-z0-9.-]*) echo "Invalid CADDY_DOMAIN in ./authelia/.authelia.env"; exit 1 ;; esac; \
	case "$$domain" in *.*) ;; *) echo "CADDY_DOMAIN must contain a dot"; exit 1 ;; esac; \
	grep -Fqx "OIDC_CONFIGURATION_URL=https://auth.$$domain/.well-known/openid-configuration" ./mealie/.mealie.env || { echo "Set OIDC_CONFIGURATION_URL to https://auth.$$domain/.well-known/openid-configuration"; exit 1; }
	@! grep -q 'REPLACE_ME' ./mealie/.mealie.env || { echo "Replace all REPLACE_ME values in ./mealie/.mealie.env"; exit 1; }
	@chmod 600 ./mealie/.mealie.env
	scp ./mealie/.mealie.env $(MEALIE_HOST):/tmp/.mealie.env
	ssh -t $(MEALIE_HOST) '\
		install -d -m 0700 "$$HOME/.config/mealie" && \
		install -m 0600 /tmp/.mealie.env "$$HOME/.config/mealie/.mealie.env" && \
		rm -f /tmp/.mealie.env \
	'

mealie-status:
	ssh -t $(MEALIE_HOST) '\
		systemctl --user status mealie.service --no-pager \
	'

wg-easy:
	scp ./wg-easy/wg-easy.container ./wg-easy/wg-easy-data.volume \
		./caddy/proxy-net.network william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo test -s /etc/wg-easy/.wg-easy.env || { echo "Missing /etc/wg-easy/.wg-easy.env - run make wg-easy-env first"; exit 1; } && \
		sudo mkdir -p /etc/containers/systemd /etc/wg-easy && \
		sudo install -Dm644 /tmp/proxy-net.network /etc/containers/systemd/proxy-net.network && \
		sudo install -Dm644 /tmp/wg-easy.container /etc/containers/systemd/wg-easy.container && \
		sudo install -Dm644 /tmp/wg-easy-data.volume /etc/containers/systemd/wg-easy-data.volume && \
		rm -f /tmp/wg-easy.container /tmp/wg-easy-data.volume /tmp/proxy-net.network && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart wg-easy.service && \
		sudo systemctl status wg-easy.service --no-pager \
	'
wg-easy-env:
	@test -s ./wg-easy/.wg-easy.env || { echo "Missing or empty wg-easy/.wg-easy.env (see wg-easy/wg-easy.env.example)"; exit 1; }
	@chmod 600 ./wg-easy/.wg-easy.env
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.wg-easy-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./wg-easy/.wg-easy.env "$$host:$$stage/.wg-easy.env"; \
	ssh -t "$$host" "sudo install -d -m 0755 /etc/wg-easy && \
		sudo install -o root -g root -m 0600 \
		'$$stage/.wg-easy.env' /etc/wg-easy/.wg-easy.env"
	@echo "Uploaded /etc/wg-easy/.wg-easy.env"
	@echo "Run 'make wg-easy' to recreate the container with the new values."

wg-easy-status:
	ssh -t william@192.168.0.129 '\
		sudo systemctl status wg-easy.service --no-pager && \
		sudo podman ps --filter name=wg-easy \
	'

# Dynamic DNS updater
DUCKDNS_HOST := william@192.168.0.129

duckdns:
	@test -s ./duckdns/.duckdns.env || { echo "Missing ./duckdns/.duckdns.env - copy duckdns/.duckdns.env.example and configure it"; exit 1; }
	scp ./duckdns/duckdns.container $(DUCKDNS_HOST):/tmp/
	ssh -t $(DUCKDNS_HOST) '\
		test -s "$$HOME/.config/duckdns/.duckdns.env" || { echo "Missing ~/.config/duckdns/.duckdns.env - run make duckdns-env first"; exit 1; } && \
		install -d -m 0700 "$$HOME/.config/duckdns" "$$HOME/.config/containers/systemd" && \
		install -m 0644 /tmp/duckdns.container "$$HOME/.config/containers/systemd/duckdns.container" && \
		rm -f /tmp/duckdns.container && \
		sudo loginctl enable-linger william && \
		systemctl --user daemon-reload && \
		if sudo systemctl cat duckdns.service >/dev/null 2>&1; then sudo systemctl disable --now duckdns.service; fi && \
		sudo rm -f /etc/containers/systemd/duckdns.container && \
		sudo systemctl daemon-reload && \
		systemctl --user restart duckdns.service && \
		systemctl --user status duckdns.service --no-pager \
	'

duckdns-env:
	@test -s ./duckdns/.duckdns.env || { echo "Missing or empty duckdns/.duckdns.env (copy duckdns/.duckdns.env.example)"; exit 1; }
	@grep -q '^SUBDOMAINS=.' ./duckdns/.duckdns.env || { echo "Set SUBDOMAINS in ./duckdns/.duckdns.env"; exit 1; }
	@grep -q '^TOKEN=.' ./duckdns/.duckdns.env || { echo "Set TOKEN in ./duckdns/.duckdns.env"; exit 1; }
	@! grep -q 'REPLACE_ME' ./duckdns/.duckdns.env || { echo "Replace REPLACE_ME in ./duckdns/.duckdns.env"; exit 1; }
	@chmod 600 ./duckdns/.duckdns.env
	@set -eu; \
	host=$(DUCKDNS_HOST); \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.duckdns-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./duckdns/.duckdns.env "$$host:$$stage/.duckdns.env"; \
	ssh -t "$$host" "install -d -m 0700 \"\$$HOME/.config/duckdns\" && \
		install -m 0600 \
		'$$stage/.duckdns.env' \"\$$HOME/.config/duckdns/.duckdns.env\""
	@echo "Uploaded ~/.config/duckdns/.duckdns.env with mode 0600."
	@echo "Run 'make duckdns' to recreate the container with the new values."

duckdns-status:
	ssh -t $(DUCKDNS_HOST) '\
		systemctl --user status duckdns.service --no-pager && \
		podman ps --filter name=duckdns \
	'

duckdns-down:
	ssh $(DUCKDNS_HOST) 'systemctl --user stop duckdns.service'

# Uptime Kuma

UPTIME_KUMA_UNITS := uptime-kuma.container uptime-kuma-data.volume

.PHONY: uptime uptime-kuma uptime-kuma-env uptime-kuma-status

uptime: uptime-kuma

uptime-kuma:
	scp $(addprefix ./uptime-kuma/,$(UPTIME_KUMA_UNITS)) \
		./caddy/proxy-net.network william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo test -s /etc/uptime-kuma/.uptime-kuma.env || { echo "Missing /etc/uptime-kuma/.uptime-kuma.env - run make uptime-kuma-env first"; exit 1; } && \
		sudo mkdir -p /etc/containers/systemd && \
		sudo install -Dm644 /tmp/proxy-net.network /etc/containers/systemd/proxy-net.network && \
		sudo install -Dm644 /tmp/uptime-kuma.container /etc/containers/systemd/uptime-kuma.container && \
		sudo install -Dm644 /tmp/uptime-kuma-data.volume /etc/containers/systemd/uptime-kuma-data.volume && \
		rm -f /tmp/proxy-net.network /tmp/uptime-kuma.container /tmp/uptime-kuma-data.volume && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart uptime-kuma.service && \
		sudo systemctl status uptime-kuma.service --no-pager \
	'

uptime-kuma-env:
	@test -s ./uptime-kuma/.uptime-kuma.env || { echo "Missing or empty uptime-kuma/.uptime-kuma.env (see uptime-kuma/uptime-kuma.env.example)"; exit 1; }
	@chmod 600 ./uptime-kuma/.uptime-kuma.env
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.uptime-kuma-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./uptime-kuma/.uptime-kuma.env "$$host:$$stage/.uptime-kuma.env"; \
	ssh -t "$$host" "sudo install -d -m 0755 /etc/uptime-kuma && \
		sudo install -o root -g root -m 0600 \
		'$$stage/.uptime-kuma.env' /etc/uptime-kuma/.uptime-kuma.env"
	@echo "Uploaded /etc/uptime-kuma/.uptime-kuma.env"
	@echo "Run 'make uptime-kuma' to recreate the container with the new values."

uptime-kuma-status:
	ssh -t william@192.168.0.129 '\
		sudo systemctl status uptime-kuma.service --no-pager && \
		sudo podman ps --filter name=uptime-kuma \
	'

.PHONY: music-assistant music-assistant-status

music-assistant:
	scp ./music-assistant/music-assistant.container \
		./music-assistant/music-assistant-data.volume \
		william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo install -Dm644 /tmp/music-assistant.container /etc/containers/systemd/music-assistant.container && \
		sudo install -Dm644 /tmp/music-assistant-data.volume /etc/containers/systemd/music-assistant-data.volume && \
		rm -f /tmp/music-assistant.container /tmp/music-assistant-data.volume && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart music-assistant.service && \
		sudo systemctl status music-assistant.service --no-pager \
	'

music-assistant-status:
	ssh -t william@192.168.0.129 '\
		sudo systemctl status music-assistant.service --no-pager && \
		sudo podman ps --filter name=music-assistant \
	'


.PHONY: vaultls vaultls-env vaultls-status vaultls-help

VAULTLS_UNITS := vaultls.container vaultls-data.volume

vaultls-help:
	@echo "  vaultls           Deploy VaulTLS Quadlet service"
	@echo "  vaultls-env       Upload vaultls/.vaultls.env"
	@echo "  vaultls-status    Show VaulTLS service status"

vaultls:
	scp $(addprefix ./vaultls/,$(VAULTLS_UNITS)) \
		./caddy/proxy-net.network william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo test -s /etc/vaultls/.vaultls.env || { echo "Missing /etc/vaultls/.vaultls.env - run make vaultls-env first"; exit 1; } && \
		sudo mkdir -p /etc/containers/systemd && \
		sudo install -Dm644 /tmp/proxy-net.network /etc/containers/systemd/proxy-net.network && \
		for f in $(VAULTLS_UNITS); do sudo install -Dm644 /tmp/$$f /etc/containers/systemd/$$f && rm -f /tmp/$$f; done && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart vaultls.service && \
		sudo systemctl status vaultls.service --no-pager \
	'

vaultls-env:
	@test -s ./vaultls/.vaultls.env || { echo "Missing or empty vaultls/.vaultls.env (copy vaultls/.vaultls.env.example and set the API secret)"; exit 1; }
	@chmod 600 ./vaultls/.vaultls.env
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.vaultls-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./vaultls/.vaultls.env "$$host:$$stage/.vaultls.env"; \
	ssh -t "$$host" "sudo install -d -m 0755 /etc/vaultls && \
		sudo install -o root -g root -m 0600 \
		'$$stage/.vaultls.env' /etc/vaultls/.vaultls.env"
	@echo "Uploaded /etc/vaultls/.vaultls.env"
	@echo "Run 'make vaultls' to deploy or recreate the container."

vaultls-status:
	ssh -t william@192.168.0.129 '\
		sudo systemctl status vaultls.service --no-pager && \
		sudo podman ps --filter name=vaultls \
	'

# Standalone database backup manager; database sources and backup destinations
# are intentionally left for the user to configure in the application.
databasement-env:
	@test -s ./databasement/.env.databasement || { echo "Missing or empty databasement/.env.databasement (copy databasement/.env.example and configure it)"; exit 1; }
	@chmod 0600 ./databasement/.env.databasement
	@ssh william@192.168.0.129 'install -d -m 0700 "$$HOME/.config/databasement"'
	@scp ./databasement/.env.databasement william@192.168.0.129:.config/databasement/.env.databasement.incoming
	@ssh william@192.168.0.129 'set -eu; \
		authelia_env="$$HOME/.config/authelia/.authelia.env"; \
		databasement_env="$$HOME/.config/databasement/.databasement.env"; \
		incoming="$$HOME/.config/databasement/.env.databasement.incoming"; \
		chmod 0600 "$$incoming"; trap '\''rm -f "$$incoming"'\'' EXIT; \
		test -s "$$authelia_env" || { echo "Missing $$authelia_env - configure Authelia first" >&2; exit 1; }; \
		domain=$$(sed -n "s/^CADDY_DOMAIN=//p" "$$authelia_env"); \
		case "$$domain" in ""|*[!A-Za-z0-9.-]*) echo "Invalid CADDY_DOMAIN in $$authelia_env" >&2; exit 1 ;; esac; \
		case "$$domain" in *.*) ;; *) echo "CADDY_DOMAIN must contain a dot" >&2; exit 1 ;; esac; \
		install -d -m 0700 "$$HOME/.config/databasement"; \
		if test -e "$$databasement_env"; then \
			grep -q "^APP_KEY=base64:" "$$databasement_env" || { echo "Existing Databasement environment file has no valid APP_KEY" >&2; exit 1; }; \
			app_key=$$(sed -n "s/^APP_KEY=//p" "$$databasement_env" | head -n 1); \
			echo "Existing Databasement APP_KEY retained"; \
		else \
			key=$$(podman run --rm docker.io/davidcrty/databasement:1.12 php artisan key:generate --show) && \
			case "$$key" in base64:*) ;; *) echo "Databasement returned an invalid APP_KEY" >&2; exit 1 ;; esac && \
			app_key="$$key"; \
		fi; \
		tmp=$$(mktemp "$$HOME/.config/databasement/.databasement.env.XXXXXXXX"); \
		{ printf "APP_KEY=%s\\nDB_CONNECTION=sqlite\\nDB_DATABASE=/data/database.sqlite\\nENABLE_QUEUE_WORKER=true\\nAPP_URL=https://databasement.%s\\nTRUSTED_PROXIES=10.89.2.10/32\\n" "$$app_key" "$$domain"; cat "$$incoming"; } > "$$tmp"; \
		install -m 0600 "$$tmp" "$$databasement_env"; rm -f "$$tmp"; \
		echo "Synced databasement/.env.databasement (APP_KEY retained or generated)"'

databasement: databasement-env
	scp ./databasement/databasement.container ./databasement/databasement-data.volume william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		test -s "$$HOME/.config/databasement/.databasement.env" && \
		install -d -m 0700 "$$HOME/.config/containers/systemd" && \
		install -m 0644 /tmp/databasement.container "$$HOME/.config/containers/systemd/databasement.container" && \
		install -m 0644 /tmp/databasement-data.volume "$$HOME/.config/containers/systemd/databasement-data.volume" && \
		rm -f /tmp/databasement.container /tmp/databasement-data.volume && \
		systemctl --user daemon-reload && \
		systemctl --user restart databasement.service && \
		systemctl --user status databasement.service --no-pager \
	'
	$(MAKE) authelia
