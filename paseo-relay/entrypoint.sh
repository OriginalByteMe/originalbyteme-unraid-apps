#!/bin/bash
set -euo pipefail

log() { echo "[unraid-paseo-relay] $*"; }

# Unraid passes a setting left empty as an empty variable, which the relay
# refuses to start with instead of using its default.
while read -r var; do
  [ -n "${!var}" ] || unset "$var"
done < <(compgen -e | grep '^PASEO_RELAY_' || true)

# `docker run <image> <command>` runs that command instead of the relay.
[ $# -eq 0 ] || exec "$@"

log "starting the relay on port ${PASEO_RELAY_PORT:-4000}; point a Paseo daemon at it with PASEO_RELAY_ENDPOINT=<this server>:<port>"
exec /app/bin/paseo_relay start
