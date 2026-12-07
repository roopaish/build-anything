#!/usr/bin/env bash
# Proves a backup can be restored, in a scratch database that is dropped afterwards. Run monthly.
# Usage: deploy/restore-drill.sh .env.production [stamp|latest]
set -euo pipefail
ENV_FILE="${1:?usage: deploy/restore-drill.sh <env file> [stamp|latest]}"
# shellcheck source=deploy/lib.sh
. "$(dirname "$0")/lib.sh"
backups_on || die "built-in backups are off; set BACKUPS=on in $ENV_FILE to use them"
TAG="${TAG:-$(current)}"
export TAG="${TAG:-latest}"
dc run --rm -T backup drill "${2:-latest}"
