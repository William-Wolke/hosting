# Docker Swarm Hosting Infrastructure
# ====================================
# All commands use the 'envy' docker context to deploy to the remote server.
#
# Initial Setup (run once):
#   1. Configure docker context: docker context create envy --docker "host=ssh://user@host"
#   2. Initialize swarm:         make swarm-init
#   3. Create networks:          make create-networks
#   4. Create secrets:           make create-secrets
#   5. Create configs:           make create-configs
#
# Migration from Docker Compose:
#   1. Backup volumes:           make backup-volumes
#   2. Migrate volume names:     make migrate-volumes
#   3. Stop compose services:    make stop-compose
#   4. Recreate networks:        make recreate-networks
#   5. Deploy as stacks:         make <service>
#
# Usage:
#   make help               Show all available commands
#   make <service>          Deploy/redeploy a service stack
#   make swarm-status       Check swarm and deployed stacks

DOCKER := docker --context envy

.PHONY: help swarm-init swarm-status create-networks stop-compose recreate-networks \
        check-secrets create-secrets create-configs update-configs \
        check-volumes inspect-volumes backup-volumes migrate-volumes \
        mealie searxng caddy caddy-build caddy-reload caddy-env redbot vaultwarden vaultwarden-env \
        vaultwarden-backup-install vaultwarden-backup vaultwarden-backup-list vaultwarden-restore \
        gluetun-qb gluetun-qb-up gluetun-qb-down copyparty technitium \
        tasks crafty tech coredns authentik homeassistant \
	podman-volume-backup-install immich immich-env immich-pull immich-status immich-gpu-info \
	mealie mealie-env mealie-migrate mealie-status \
	wg-easy wg-easy-env wg-easy-status \
	duckdns duckdns-env duckdns-status
	
# =============================================================================
# Help
# =============================================================================

help:
	@echo "Docker Swarm Hosting Infrastructure"
	@echo "===================================="
	@echo ""
	@echo "Swarm Setup (run once):"
	@echo "  swarm-init         Initialize Docker Swarm on remote server"
	@echo "  swarm-status       Check Swarm status and node info"
	@echo "  create-networks    Create overlay networks (proxy-net, wg-easy)"
	@echo ""
	@echo "Migration (compose -> swarm):"
	@echo "  stop-compose       Stop all docker-compose services"
	@echo "  recreate-networks  Remove bridge networks, create overlay networks"
	@echo ""
	@echo "Setup Commands:"
	@echo "  check-secrets    Check which secrets/configs exist vs needed"
	@echo "  create-secrets   Create missing secrets interactively"
	@echo "  create-configs   Create configs from local files"
	@echo "  update-configs   Update all configs (removes and recreates)"
	@echo "  check-volumes    Check volume naming for swarm compatibility"
	@echo "  backup-volumes   Backup volumes before migration"
	@echo "  migrate-volumes  Rename volumes from compose naming to swarm naming"
	@echo ""
	@echo "Service Deployment:"
	@echo "  mealie           Recipe manager"
	@echo "  searxng          Privacy-respecting metasearch engine"
	@echo "  caddy            Deploy Quadlet units for caddy + crowdsec"
	@echo "  caddy-build      Build caddy image on remote host, then deploy"
	@echo "  caddy-reload     Reload caddy config without full restart"
	@echo "  caddy-env        Upload remotes .env file for caddy"
	@echo "  redbot           Discord bot"
	@echo "  vaultwarden      Migrate Vaultwarden to rootless Podman Quadlet"
	@echo "  vaultwarden-env  Install Vaultwarden environment secrets"
	@echo "  vaultwarden-backup-install  Install the rootless backup timer"
	@echo "  vaultwarden-backup  Run a backup now"
	@echo "  vaultwarden-backup-list  List available backups"
	@echo "  vaultwarden-restore  Restore a named backup"
	@echo "  wg-easy          WireGuard VPN management UI"
	@echo "  gluetun-qb       VPN + qBittorrent + Prowlarr (docker-compose, not swarm)"
	@echo "  duckdns          Dynamic DNS updater"
	@echo "  copyparty        File sharing"
	@echo "  uptime-kuma      Deploy Uptime Kuma Quadlet units"
	@echo "  uptime-kuma-env  Upload uptime-kuma/.uptime-kuma.env"
	@echo "  uptime-kuma-status Show Uptime Kuma service status"
	@echo "  tasks            Task management"
	@echo "  crafty           Minecraft server manager"
	@echo "  authentik        Identity provider / SSO"
	@echo "  immich           Deploy Quadlet units for immich (server, ML, postgres, valkey)"
	@echo "  immich-env       Upload immich/.immich.env to /etc/immich/.immich.env"
	@echo "  immich-pull      Pre-pull immich images"
	@echo "  immich-status    Show status of all immich units"
	@echo "  immich-gpu-info  Show AMD GPU devices + gfx target for HSA_OVERRIDE_GFX_VERSION"
	@echo "  mealie           Deploy Quadlet units for mealie"
	@echo "  mealie-env       Upload /etc/mealie/.mealie.env"
	@echo "  mealie-migrate   Backup and migrate old Docker volume to Podman volume"
	@echo "  mealie-status    Show Mealie service status"
	@echo "  wg-easy          Deploy Quadlet units for wg-easy"
	@echo "  wg-easy-env      Upload wg-easy/.wg-easy.env to /etc/wg-easy/.wg-easy.env"
	@echo "  wg-easy-status   Show wg-easy service status"
	@echo "  music-assistant        Deploy Music Assistant Quadlet units"
	@echo "  music-assistant-status Show Music Assistant service status"
	@echo ""
	@echo "Note: gluetun-qb uses docker-compose instead of swarm due to"
	@echo "      network_mode:container dependency (not supported in swarm)"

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

# Stop all docker-compose services before migrating to swarm
# Does NOT stop gluetun-qb (stays on compose)
stop-compose:
	@echo "Stopping all compose services..."
	@echo "(This may show warnings for services not running - that's OK)"
	@echo ""
	-$(DOCKER) compose -f ./caddy/compose.yml down
	-$(DOCKER) compose -f ./authentik/compose.yml down
	-$(DOCKER) compose -f ./searxng/compose.yml down
	-$(DOCKER) compose -f ./vaultwarden/compose.yml down
	-$(DOCKER) compose -f ./uptime-kuma/compose.yml down
	-$(DOCKER) compose -f ./copyparty/compose.yml down
	-$(DOCKER) compose -f ./technitium/compose.yml down
	-$(DOCKER) compose -f ./tasks/compose.yml down
	-$(DOCKER) compose -f ./mealie/compose.yml down
	-$(DOCKER) compose -f ./wg-easy/compose.yml down
	-$(DOCKER) compose -f ./redbot/compose.yml down
	-$(DOCKER) compose -f ./crafty/compose.yml down
	-$(DOCKER) compose -f ./duckdns/compose.yml down
	@echo ""
	@echo "All compose services stopped."
	@echo "Note: gluetun-qb was NOT stopped (stays on docker-compose)"

# Remove old bridge networks and create overlay networks
# Run this after stop-compose and before deploying stacks
recreate-networks:
	@echo "Removing old bridge networks..."
	-$(DOCKER) network rm proxy-net 2>/dev/null && echo "Removed: proxy-net" || echo "proxy-net not found or in use"
	-$(DOCKER) network rm wg-easy 2>/dev/null && echo "Removed: wg-easy" || echo "wg-easy not found or in use"
	@echo ""
	@$(MAKE) create-networks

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
	'# Identity provider / SSO

authentik:
	$(DOCKER) stack rm authentik || true
	$(DOCKER) stack deploy -c ./authentik/compose.yml authentik

# =============================================================================
# Services - Networking
# =============================================================================

# DNS server (used by WireGuard clients)
tech:
	$(DOCKER) stack rm technitium || true
	$(DOCKER) stack deploy -c ./technitium/compose.yml technitium

# =============================================================================
# Services - Applications
# =============================================================================

# Privacy-respecting search engine
searxng:
	$(DOCKER) stack rm searxng || true
	$(DOCKER) stack deploy -c ./searxng/compose.yml searxng

# Migrate the existing Swarm service and its data to rootless Podman.
VAULTWARDEN_UNITS := vaultwarden.container vaultwarden-data.volume
VAULTWARDEN_BACKUP_UNITS := vaultwarden-backup.service vaultwarden-backup.timer
VAULTWARDEN_HOST := william@192.168.0.129
VAULTWARDEN_BACKUP_DIR := /mnt/storage-box-1/backups/vaultwarden

vaultwarden:
	@set -eu; \
	host="$(VAULTWARDEN_HOST)"; \
	stage=$$(mktemp -d); \
	remote_stage=""; \
	cutover=false; \
	cleanup() { \
		status=$$?; \
		if [ "$$cutover" = true ]; then \
			ssh "$$host" 'systemctl --user stop vaultwarden.service >/dev/null 2>&1 || true; systemctl --user disable --now vaultwarden-backup.timer >/dev/null 2>&1 || true'; \
			ssh -t "$$host" 'sudo systemctl enable --now vaultwarden-backup.timer >/dev/null 2>&1 || true'; \
			$(DOCKER) stack deploy -c ./vaultwarden/compose.yml vaultwarden || true; \
		fi; \
		if [ -n "$$remote_stage" ]; then ssh "$$host" "rm -rf -- '$$remote_stage'" >/dev/null 2>&1 || true; fi; \
		rm -rf "$$stage"; \
		exit "$$status"; \
	}; \
	trap cleanup EXIT; \
	ssh "$$host" 'test -s ~/.config/vaultwarden/vaultwarden.env || { echo "Missing ~/.config/vaultwarden/vaultwarden.env; run make vaultwarden-env first"; exit 1; }; mountpoint -q /mnt/storage-box-1 || { echo "/mnt/storage-box-1 is not mounted"; exit 1; }; mkdir -p /mnt/storage-box-1/backups/vaultwarden && test -w /mnt/storage-box-1/backups/vaultwarden || { echo "Vaultwarden backup directory is not writable by william"; exit 1; }'; \
	remote_stage=$$(ssh "$$host" 'umask 077; mktemp -d "$$HOME/.vaultwarden-migration.XXXXXXXX"'); \
	DOCKER_CONTEXT=envy bash ./vaultwarden/scripts/backup-docker.sh "$$stage"; \
	archive=$$(find "$$stage" -maxdepth 1 -type f -name 'vaultwarden-backup-*.tar.gz' -print -quit); \
	test -n "$$archive" || { echo "Docker migration backup was not created"; exit 1; }; \
	scp "$$archive" "$$host:$$remote_stage/backup.tar.gz"; \
	ssh "$$host" "chmod 0600 '$$remote_stage/backup.tar.gz'"; \
	scp $(addprefix ./vaultwarden/,$(VAULTWARDEN_UNITS)) \
		./vaultwarden/scripts/backup.sh ./vaultwarden/scripts/restore.sh \
		$(addprefix ./vaultwarden/scripts/,$(VAULTWARDEN_BACKUP_UNITS)) \
		"$$host:/tmp/"; \
	ssh -t "$$host" 'set -eu; \
		mountpoint -q /mnt/storage-box-1 || { echo "/mnt/storage-box-1 is not mounted"; exit 1; }; \
		mkdir -p /mnt/storage-box-1/backups/vaultwarden; \
		test -w /mnt/storage-box-1/backups/vaultwarden || { echo "Vaultwarden backup directory is not writable by william"; exit 1; }; \
		install -d -m 0700 ~/.config/containers/systemd ~/.config/systemd/user ~/.local/bin; \
		install -m 0644 /tmp/vaultwarden.container ~/.config/containers/systemd/vaultwarden.container; \
		install -m 0644 /tmp/vaultwarden-data.volume ~/.config/containers/systemd/vaultwarden-data.volume; \
		install -m 0755 /tmp/backup.sh ~/.local/bin/vaultwarden-backup.sh; \
		install -m 0755 /tmp/restore.sh ~/.local/bin/vaultwarden-restore.sh; \
		install -m 0644 /tmp/vaultwarden-backup.service ~/.config/systemd/user/vaultwarden-backup.service; \
		install -m 0644 /tmp/vaultwarden-backup.timer ~/.config/systemd/user/vaultwarden-backup.timer; \
		sudo loginctl enable-linger william; \
		systemctl --user daemon-reload; \
		rm -f /tmp/vaultwarden.container /tmp/vaultwarden-data.volume /tmp/backup.sh /tmp/restore.sh /tmp/vaultwarden-backup.service /tmp/vaultwarden-backup.timer'; \
	cutover=true; \
	ssh -t "$$host" 'sudo systemctl disable --now vaultwarden-backup.timer vaultwarden-backup.service'; \
	$(DOCKER) stack rm vaultwarden; \
	for attempt in $$(seq 1 30); do \
		if ! $(DOCKER) service inspect vaultwarden_vaultwarden >/dev/null 2>&1; then break; fi; \
		sleep 2; \
	done; \
	$(DOCKER) service inspect vaultwarden_vaultwarden >/dev/null 2>&1 && { echo "Swarm service did not stop; rolling back"; exit 1; } || true; \
	ssh -t "$$host" "set -eu; \
		archive=/mnt/storage-box-1/backups/vaultwarden/vaultwarden-backup-migration.tar.gz; \
		mv '$$remote_stage/backup.tar.gz' \"\$$archive\"; \
		sha256sum \"\$$archive\" >\"\$$archive.sha256\"; \
		systemctl --user enable vaultwarden-backup.timer; \
		~/.local/bin/vaultwarden-restore.sh \"\$$archive\"; \
		systemctl --user start vaultwarden.service; \
		systemctl --user enable --now vaultwarden-backup.timer && \
		systemctl --user status vaultwarden.service vaultwarden-backup.timer --no-pager && \
		sudo systemctl disable vaultwarden-backup.timer && \
		rm -f /tmp/vaultwarden.container /tmp/vaultwarden-data.volume /tmp/backup.sh /tmp/restore.sh /tmp/vaultwarden-backup.service /tmp/vaultwarden-backup.timer"; \
	cutover=false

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
		sudo loginctl enable-linger william && \
		systemctl --user daemon-reload && systemctl --user enable --now vaultwarden-backup.timer && \
		rm -f /tmp/backup.sh /tmp/restore.sh /tmp/vaultwarden-backup.service /tmp/vaultwarden-backup.timer'

vaultwarden-backup:
	ssh $(VAULTWARDEN_HOST) 'systemctl --user start vaultwarden-backup.service'

vaultwarden-backup-list:
	ssh $(VAULTWARDEN_HOST) 'ls -lht $(VAULTWARDEN_BACKUP_DIR)/vaultwarden-backup-*.tar.gz 2>/dev/null | head -10 || echo "No backups found"'

vaultwarden-restore:
	@test -n "$(BACKUP)" || { echo "Usage: make vaultwarden-restore BACKUP=vaultwarden-backup-YYYYMMDD-HHMMSS.tar.gz"; exit 1; }
	ssh -t $(VAULTWARDEN_HOST) "~/.local/bin/vaultwarden-restore.sh '$(VAULTWARDEN_BACKUP_DIR)/$(BACKUP)'"

# Discord bot
redbot:
	$(DOCKER) stack rm redbot || true
	sleep 5
	$(DOCKER) stack deploy -c ./redbot/compose.yml redbot

redbot-playlist-sync-install:

	

# File sharing
copyparty:
	$(DOCKER) stack rm copyparty || true
	$(DOCKER) stack deploy -c ./copyparty/compose.yml copyparty

# Task management
tasks:
	$(DOCKER) stack rm tasks || true
	$(DOCKER) stack deploy -c ./tasks/compose.yml tasks

# Minecraft server manager
crafty:
	$(DOCKER) stack rm crafty || true
	$(DOCKER) stack deploy -c ./crafty/compose.yml crafty

# =============================================================================
# Services - Docker Compose (not Swarm compatible)
# =============================================================================

# VPN container with qBittorrent, Prowlarr, FlareSolverr
# Uses network_mode:container which is not supported in Swarm mode
gluetun-qb: gluetun-qb-up

gluetun-qb-up:
	$(DOCKER) compose -f ./gluetun-qb/compose.yml up -d

gluetun-qb-down:
	$(DOCKER) compose -f ./gluetun-qb/compose.yml down

# =============================================================================
# Backup Management
# =============================================================================

homeassistant:
	scp ./homeassistant/homeassistant.container ./homeassistant/homeassistant-config.volume \
		william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo install -Dm644 /tmp/homeassistant.container /etc/containers/systemd/homeassistant.container && \
		sudo install -Dm644 /tmp/homeassistant-config.volume /etc/containers/systemd/homeassistant-config.volume && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart homeassistant.service && \
		sudo systemctl status homeassistant.service --no-pager \
	'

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
IMMICH_SERVICES := immich-valkey.service immich-postgres.service \
	immich-machine-learning.service immich-server.service

immich:
	scp $(addprefix ./immich/,$(IMMICH_UNITS)) william@192.168.0.129:/tmp/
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

mealie:
	scp $(addprefix ./mealie/,$(MEALIE_UNITS)) william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo test -s /etc/mealie/.mealie.env || { echo "Missing /etc/mealie/.mealie.env - run make mealie-env first"; exit 1; } && \
		sudo mkdir -p /etc/containers/systemd && \
		for f in $(MEALIE_UNITS); do sudo install -Dm644 /tmp/$$f /etc/containers/systemd/$$f && rm -f /tmp/$$f; done && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart proxy-net-network.service || true && \
		sudo systemctl restart mealie.service && \
		sudo systemctl status mealie.service --no-pager \
	'

mealie-env:
	scp ./mealie/.mealie.env william@192.168.0.129:/tmp/.mealie.env 
	ssh -t william@192.168.0.129 '\
		sudo install -d -m 0755 /etc/mealie && \
		sudo install -Dm600 /tmp/.mealie.env /etc/mealie/.mealie.env \
	'

mealie-migrate:
	./mealie/scripts/migrate-volume.sh migrate

mealie-status:
	ssh -t william@192.168.0.129 '\
		systemctl status mealie.service --no-pager \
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
# Dynamic DNS updater (Podman Quadlet)
duckdns:
	scp ./duckdns/duckdns.container william@192.168.0.129:/tmp/
	ssh -t william@192.168.0.129 '\
		sudo test -s /etc/duckdns/.duckdns.env || { echo "Missing /etc/duckdns/.duckdns.env - run make duckdns-env first"; exit 1; } && \
		sudo mkdir -p /etc/containers/systemd && \
		sudo install -Dm644 /tmp/duckdns.container /etc/containers/systemd/duckdns.container && \
		rm -f /tmp/duckdns.container && \
		sudo systemctl daemon-reload && \
		sudo systemctl restart duckdns.service && \
		sudo systemctl status duckdns.service --no-pager \
	'

duckdns-env:
	@test -s ./duckdns/.duckdns.env || { echo "Missing or empty duckdns/.duckdns.env (see duckdns/duckdns.env.example)"; exit 1; }
	@chmod 600 ./duckdns/.duckdns.env
	@set -eu; \
	host=william@192.168.0.129; \
	stage=$$(ssh "$$host" 'mktemp -d "$$HOME/.duckdns-env.XXXXXXXX"'); \
	trap 'ssh "$$host" "rm -rf \"$$stage\"" || true' EXIT; \
	scp ./duckdns/.duckdns.env "$$host:$$stage/.duckdns.env"; \
	ssh -t "$$host" "sudo install -d -m 0755 /etc/duckdns && \
		sudo install -o root -g root -m 0600 \
		'$$stage/.duckdns.env' /etc/duckdns/.duckdns.env"
	@echo "Uploaded /etc/duckdns/.duckdns.env"
	@echo "Run 'make duckdns' to recreate the container with the new values."

duckdns-status:
	ssh -t william@192.168.0.129 '\
		sudo systemctl status duckdns.service --no-pager && \
		sudo podman ps --filter name=duckdns \
	'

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
