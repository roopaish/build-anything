#!/usr/bin/env bash
# Runs an already built release. Usage: TAG=<release> deploy/switch.sh <env file>
set -euo pipefail
ENV_FILE="${1:?usage: TAG=<release> deploy/switch.sh <env file>}"
# shellcheck source=deploy/lib.sh
. "$(dirname "$0")/lib.sh"
: "${TAG:?set TAG}"
export TAG
docker image inspect "$PROJECT-api:$TAG" >/dev/null 2>&1 || die "no image for $TAG"
activate_web "$TAG"
dc up -d --no-build --remove-orphans
wait_healthy
