#!/usr/bin/env bash
set -Eeuo pipefail

: "${UPTIME_KUMA_PUSH_URL:?UPTIME_KUMA_PUSH_URL is required}"

readonly apps=(
    qbittorrent.service
    prowlarr.service
    flaresolverr.service
)
readonly curl_image=docker.io/curlimages/curl:latest
status=down
message="Mullvad egress check failed; stopping app services"
probe_output=""
stop_failed=0
app_start_failed=0
push_failed=0

publish_status() {
    curl --silent --fail --get \
        --connect-timeout 5 --max-time 10 \
        --data-urlencode "status=$status" \
        --data-urlencode "msg=$message" \
        "$UPTIME_KUMA_PUSH_URL" >/dev/null
}

if systemctl --user is-active --quiet gluetun.service &&
    podman healthcheck run gluetun_mullvad >/dev/null 2>&1 &&
    probe_output=$(podman run --rm --pull=never \
        --network=container:gluetun_mullvad "$curl_image" \
        --fail --silent --show-error --max-time 15 \
        https://am.i.mullvad.net/connected 2>/dev/null) &&
    grep -Fq "You are connected to Mullvad" <<<"$probe_output"; then
    status=up
    message="Mullvad egress verified"
    if ! publish_status; then
        push_failed=1
    fi
    if ! systemctl --user start --no-block "${apps[@]}"; then
        echo "Mullvad egress is healthy, but one or more app services failed to start." >&2
        app_start_failed=1
    fi
else
    if ! publish_status; then
        push_failed=1
    fi
    if ! systemctl --user stop "${apps[@]}"; then
        message+="; one or more app services failed to stop"
        stop_failed=1
    fi
fi

if (( push_failed )); then
    echo "Failed to update the Uptime Kuma Gluetun Push monitor." >&2
fi

if (( stop_failed || app_start_failed || push_failed )); then
    exit 1
fi
