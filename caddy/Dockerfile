FROM docker.io/library/caddy:2.11-builder AS builder

	# --with github.com/mholt/caddy-l4 \
RUN xcaddy build \
	--with github.com/caddy-dns/duckdns@v0.5.0 \
	--with github.com/porech/caddy-maxmind-geolocation \
	--with github.com/caddyserver/transform-encoder@v0.0.0-20261214190648-aa38ba9fac31 \
	--with github.com/hslatman/caddy-crowdsec-bouncer@v0.15.2 \
	--with github.com/hslatman/caddy-crowdsec-bouncer@v0.15.2 \
	--with github.com/hslatman/caddy-crowdsec-bouncer@v0.15.2

FROM docker.io/library/caddy:2.11

COPY --from=builder /usr/bin/caddy /usr/bin/caddy

# Entrypoint script to load secrets as environment variables
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
