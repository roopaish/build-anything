#!/usr/bin/env bash
# Checks an env file before anything is built. Usage: deploy/preflight.sh .env.production
set -euo pipefail
ENV_FILE="${1:?usage: deploy/preflight.sh <env file>}"
# shellcheck source=deploy/lib.sh
. "$(dirname "$0")/lib.sh"
bad=0
no() { echo "  - $*" >&2; bad=1; }

# Adapt: every key the API refuses to start without, plus one *_HOST per web app.
REQUIRED="POSTGRES_PASSWORD API_HOST PUBLIC_URL CORS_ORIGINS"

say "Checking $ENV_FILE"
for k in $REQUIRED; do
  [ -n "$(get "$k")" ] || no "$k is empty"
done
# Names only, never values.
while IFS='=' read -r k v; do
  case "$v" in
    *example.com*) no "$k still says example.com" ;;
    *TODO*) no "$k still says TODO" ;;
  esac
done < <(grep -E '^[A-Z_0-9]+=' "$ENV_FILE")
pw=$(get POSTGRES_PASSWORD)
[[ "$pw" =~ ^[A-Za-z0-9]{16,}$ ]] || no "POSTGRES_PASSWORD must be 16 or more letters and digits (it goes into a URL)"
[ "$(get PUBLIC_URL)" = "https://$(get API_HOST)" ] || no "PUBLIC_URL must be https://API_HOST"
for app in $WEB_APPS; do
  k="$(printf '%s' "$app" | tr '[:lower:]-' '[:upper:]_')_HOST"
  [ -n "$(get "$k")" ] || { no "$k is empty"; continue; }
  [[ ",$(get CORS_ORIGINS)," == *",https://$(get "$k"),"* ]] || no "CORS_ORIGINS is missing https://$k"
done

command -v docker >/dev/null || no "docker isn't installed"
free=$(df -Pk . | awk 'NR==2 {print int($4/1048576)}')
[ "$free" -ge 5 ] || no "only ${free} GB of disk left, 5 needed"
if ! backups_on; then
  echo "  warning: built-in backups are off (BACKUPS=off); back up the database and uploads volume yourself" >&2
elif [ "$(get APP_ENV production)" != staging ]; then
  # Backups hold every user's data: outside staging they are always encrypted, on the server and off it.
  grep -qsE '^BACKUP_PASSPHRASE=.{16,}' "${BACKUP_ENV_FILE:-deploy/backup.env}" || no "set BACKUP_PASSPHRASE (16+ characters) in deploy/backup.env: backups are refused without it"
  grep -qsE '^RCLONE_REMOTE=.+' "${BACKUP_ENV_FILE:-deploy/backup.env}" || echo "  warning: backups stay on this server only (deploy/backup.env)" >&2
fi
[ "$bad" = 0 ] || die "fix the points above first"
echo "ok"
