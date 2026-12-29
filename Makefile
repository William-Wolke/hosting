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
ANSIBLE_BECOME_FLAGS ?= -K
ANSIBLE_PLAYBOOK := ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i ansible/inventory/hosts.yml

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
	duckdns duckdns-env duckdns-status duckdns-down lldap lldap-env lldap-status lldap-down crowdsec-env \
	authelia prowlarr-authelia authelia-env authelia-secret-check authelia-validate authelia-status authelia-down authelia-backup \
	databasement databasement-env \
	ansible-check
	
# =============================================================================
# Help
# =============================================================================

help:
	@echo "Service Deployment:"
	@echo "  ansible-check    Dry-run Ansible site playbook (--check --diff)"
	@echo "  mealie           Recipe manager"
	@echo "  caddy            Deploy Caddy and CrowdSec Quadlets with Ansible"
	@echo "  goaccess         Deploy the private Caddy traffic dashboard with Ansible"
	@echo "  caddy-build      Build caddy image on remote host, then deploy"
	@echo "  caddy-reload     Sync and reload the Caddyfile with Ansible"
	@echo "  caddy-env        Sync Caddy's private environment with Ansible"
	@echo "  crowdsec-env     Sync CrowdSec's private environment with Ansible"
	@echo "  redbot           Deploy Redbot as a rootless user Quadlet with Ansible"
	@echo "  redbot-env       Sync the Redbot token with Ansible"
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
	@echo "  gluetun-qb                Deploy rootless Gluetun and app Quadlets with Ansible"
	@echo "  gluetun-qb-env            Sync Gluetun credentials with Ansible"
	@echo "  gluetun-qb-monitor-env    Sync the Uptime Kuma Push URL with Ansible"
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
	@echo "  authelia         Deploy Authelia with Ansible and reload Caddy after health passes"
	@echo "  prowlarr-authelia Apply the Prowlarr Authelia policy and Caddy route"
	@echo "  authelia-env     Sync Authelia environment and OIDC hashes with Ansible"
	@echo "  authelia-secret-check Validate Authelia OIDC hashes with Ansible"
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
	@echo "  databasement-env Sync Databasement runtime settings with Ansible"
	@echo ""
	@echo "Note: gluetun-qb uses rootless Podman Quadlets to share Gluetun's network namespace."

ansible-check:
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --check --diff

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
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags caddy

# GoAccess traffic dashboard
.PHONY: goaccess goaccess-install goaccess-status

goaccess: goaccess-install
	@$(MAKE) caddy

goaccess-install:
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags goaccess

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
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags caddy-env

crowdsec-env:
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags crowdsec-env

# Reload Caddy configuration using the container's existing environment
caddy-reload:
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags caddy-reload

# Stop the retired Authentik stack without removing its persistent volumes.
authentik-down:
	$(DOCKER) stack rm authentik

LLDAP_UNITS := lldap.container lldap-data.volume authelia-lldap.network
AUTHELIA_HOST := william@192.168.0.129

lldap:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags lldap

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

# Deploy Authelia and its config through Ansible.
authelia:
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags authelia

# Apply the proxy-only Prowlarr port, Authelia policy, Caddy route, and Prowlarr auth mode.
prowlarr-authelia:
	$(MAKE) gluetun-qb
	$(MAKE) authelia
	ssh $(AUTHELIA_HOST) 'set -eu; config=/home/william/Documents/hosting/prowlarr/data/config.xml; test -f "$$config"; count=$$(grep -c "<AuthenticationMethod>" "$$config" || true); test "$$count" -eq 1; backup="$$config.before-authelia.$$(date -u +%Y%m%dT%H%M%SZ)"; cp -p "$$config" "$$backup"; systemctl --user stop prowlarr.service; if sed -i "s|<AuthenticationMethod>[^<]*</AuthenticationMethod>|<AuthenticationMethod>External</AuthenticationMethod>|" "$$config"; then systemctl --user start prowlarr.service; else systemctl --user start prowlarr.service; exit 1; fi; grep -q "<AuthenticationMethod>External</AuthenticationMethod>" "$$config"'

authelia-env:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags authelia-env

authelia-secret-check:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags authelia-secret-check

authelia-validate:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags authelia-validate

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
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags vaultwarden

vaultwarden-env:
	@test -s ./vaultwarden/.vaultwarden.env || { echo "Missing ./vaultwarden/.vaultwarden.env (see .vaultwarden.env.example)"; exit 1; }
	@chmod 600 ./vaultwarden/.vaultwarden.env
	@set -eu; \
	host="$(VAULTWARDEN_HOST)"; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.vaultwarden-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./vaultwarden/.vaultwarden.env "$$host:$$stage/.vaultwarden.env"; \
	ssh "$$host" "install -d -m 0700 ~/.config/vaultwarden && \
		install -m 0600 '$$stage/.vaultwarden.env' ~/.config/vaultwarden/.vaultwarden.env"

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

# Discord bot - deployed as a rootless user Quadlet by Ansible.
REDBOT_HOST := william@192.168.0.129

redbot:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags redbot

redbot-env:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags redbot-env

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
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags copyparty

# =============================================================================
# Services
# =============================================================================

# Rootless Podman Quadlets sharing Gluetun's network namespace.
gluetun-qb: gluetun-qb-up

gluetun-qb-up:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags gluetun-qb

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
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags gluetun-qb-env

gluetun-qb-monitor-env:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags gluetun-qb-monitor-env

# =============================================================================
# Backup Management
# =============================================================================

homeassistant:
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags homeassistant

coredns:
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags coredns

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
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags immich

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
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags mealie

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
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags wg-easy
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
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags duckdns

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
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags uptime-kuma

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
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags music-assistant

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
	$(ANSIBLE_PLAYBOOK) $(ANSIBLE_BECOME_FLAGS) ansible/playbooks/site.yml --tags vaultls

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
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags databasement-env

databasement:
	$(ANSIBLE_PLAYBOOK) ansible/playbooks/site.yml --tags databasement
	$(MAKE) authelia
