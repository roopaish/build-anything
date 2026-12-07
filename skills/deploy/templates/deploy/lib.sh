# shellcheck shell=bash
# Shared by the scripts in this folder. Expects ENV_FILE. Values are read, never sourced: secrets can hold any character.
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

die() { echo "error: $*" >&2; exit 1; }
say() { echo "==> $*"; }

[ -n "${ENV_FILE:-}" ] && [ -f "$ENV_FILE" ] || die "env file '${ENV_FILE:-}' not found"
export ENV_FILE

# get KEY [default]
get() {
  local v
  v=$(grep -E "^$1=" "$ENV_FILE" | tail -n 1 | cut -d= -f2-) || true
  v="${v%$'\r'}"
  case "$v" in
    \"*\") v="${v#\"}"; v="${v%\"}" ;;
    \'*\') v="${v#\'}"; v="${v%\'}" ;;
  esac
  printf '%s' "${v:-${2:-}}"
}

PROJECT="${COMPOSE_PROJECT_NAME:-$(get COMPOSE_PROJECT_NAME app)}"
WEB_DIR="$(get WEB_DIR ./deploy/web)"
# The single-page web apps Caddy serves, one folder each (e.g. "web admin"). Empty for an API only.
WEB_APPS="$(get WEB_APPS web)"
STATE="$WEB_DIR/.state-$PROJECT"
RELEASES="$WEB_DIR/.releases-$PROJECT"

# A changed Caddyfile restarts the proxy (compose passes it to the proxy as a label or env value).
CADDYFILE_SHA=$(cksum deploy/Caddyfile | cut -d' ' -f1)
export CADDYFILE_SHA

# Built-in nightly backups run only with BACKUPS=on in the env file (off by default).
backups_on() { [ "$(get BACKUPS off)" = on ]; }
dc() {
  local -a profiles=(--profile prod)
  if backups_on; then profiles+=(--profile backup); fi
  docker compose -p "$PROJECT" -f docker-compose.yml -f deploy/compose.prod.yml --env-file "$ENV_FILE" "${profiles[@]}" "$@"
}

current() { cat "$STATE/current" 2>/dev/null || true; }
previous() { cat "$STATE/previous" 2>/dev/null || true; }

# Puts a release's web files in place. Old hashed files stay (open tabs still ask for them), pages go last.
activate_web() {
  local app
  [ -d "$RELEASES/$1" ] || die "no web files for $1"
  for app in $WEB_APPS; do
    mkdir -p "$WEB_DIR/$app"
    (cd "$RELEASES/$1/$app" && tar cf - --exclude=./index.html .) | tar xf - -C "$WEB_DIR/$app"
    cp "$RELEASES/$1/$app/index.html" "$WEB_DIR/$app/.index.tmp"
    mv "$WEB_DIR/$app/.index.tmp" "$WEB_DIR/$app/index.html"
  done
  if [ -d "$RELEASES/$1/site" ]; then
    mkdir -p "$WEB_DIR/site"
    cp -R "$RELEASES/$1/site/." "$WEB_DIR/site/"
  fi
  if [ -d "$RELEASES/$1/well-known" ]; then
    mkdir -p "$WEB_DIR/well-known"
    cp -R "$RELEASES/$1/well-known/." "$WEB_DIR/well-known/"
  fi
}

api_healthy() { dc exec -T api wget -qO /dev/null http://127.0.0.1:8080/health 2>/dev/null; }

wait_healthy() { # up to two minutes
  for _ in $(seq 60); do
    if api_healthy; then return 0; fi
    sleep 2
  done
  return 1
}

# The whole way in: Caddy's certificate for the API host, then the API.
public_healthy() {
  local host port
  host=$(get API_HOST)
  port=$(get HTTPS_PORT 443)
  local -a insecure=()
  if [ "${ALLOW_SELF_SIGNED:-0}" = 1 ]; then insecure=(-k); fi
  curl -fsS "${insecure[@]}" -m 10 --retry 10 --retry-delay 3 --retry-all-errors -o /dev/null --resolve "$host:$port:127.0.0.1" "https://$host:$port/health"
}
