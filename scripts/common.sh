#!/usr/bin/env bash
# Shared by deployment, checks and scheduled report generation.
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export LC_ALL=C
log() { printf '[%s] %s\n' "$(date '+%F %T%z')" "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
env_value() {
  awk -v key="$1" 'index($0,key "=")==1 {sub(/^[^=]*=/, ""); sub(/\r$/, ""); value=$0} END {print value}' "$ROOT/.env"
}
load_env() {
  [[ -f "$ROOT/.env" ]] || die 'Run init.sh before this command.'
  WEB_PORT=$(env_value WEB_PORT)
  [[ "$WEB_PORT" =~ ^[0-9]+$ && ${#WEB_PORT} -le 5 ]] || die 'WEB_PORT must be an integer.'
  [[ "$WEB_PORT" -ge 1024 && "$WEB_PORT" -le 65535 ]] || die 'WEB_PORT must be between 1024 and 65535 for non-root Nginx.'
  DISK_THRESHOLD=$(env_value DISK_THRESHOLD); DISK_THRESHOLD=${DISK_THRESHOLD:-80}
  MEM_THRESHOLD=$(env_value MEM_THRESHOLD); MEM_THRESHOLD=${MEM_THRESHOLD:-90}
  DEPLOY_TIMEOUT=$(env_value DEPLOY_TIMEOUT); DEPLOY_TIMEOUT=${DEPLOY_TIMEOUT:-120}
  TOP_N=$(env_value TOP_N); TOP_N=${TOP_N:-10}
  COMPOSE_PROJECT_NAME=$(env_value COMPOSE_PROJECT_NAME); COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME:-logops}
  BIND_ADDRESS=$(env_value BIND_ADDRESS); BIND_ADDRESS=${BIND_ADDRESS:-0.0.0.0}
  for n in "$DISK_THRESHOLD" "$MEM_THRESHOLD"; do
    [[ "$n" =~ ^[0-9]+$ && ${#n} -le 3 && "$n" -le 100 ]] || die 'Thresholds must be integers from 0 to 100.'
  done
  [[ "$DEPLOY_TIMEOUT" =~ ^[1-9][0-9]*$ && ${#DEPLOY_TIMEOUT} -le 4 ]] || die 'Invalid DEPLOY_TIMEOUT.'
  [[ "$TOP_N" =~ ^[1-9][0-9]*$ && ${#TOP_N} -le 5 && "$TOP_N" -le 10000 ]] || die 'Invalid TOP_N.'
  [[ "$COMPOSE_PROJECT_NAME" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || die 'Invalid COMPOSE_PROJECT_NAME.'
  export WEB_PORT BIND_ADDRESS COMPOSE_PROJECT_NAME
}
docker_init() {
  command -v docker >/dev/null 2>&1 || die 'Docker is missing.'
  DOCKER=(docker)
  if ! docker info >/dev/null 2>&1; then
    if command -v sudo >/dev/null 2>&1 && sudo -n docker info >/dev/null 2>&1; then
      DOCKER=(sudo -n '--preserve-env=LOGOPS_IMAGE,WEB_PORT,BIND_ADDRESS,COMPOSE_PROJECT_NAME' docker)
    else
      die 'Docker unavailable or permission denied. Start Docker; if required run sudo -v, then retry.'
    fi
  fi
  "${DOCKER[@]}" compose version >/dev/null || die 'Docker Compose v2 is missing.'
}
dc() { "${DOCKER[@]}" compose --project-directory "$ROOT" --env-file "$ROOT/.env" -p "$COMPOSE_PROJECT_NAME" -f "$ROOT/compose.yml" "$@"; }
wait_healthy() {
  local elapsed=0 id state
  while [[ "$elapsed" -lt "$DEPLOY_TIMEOUT" ]]; do
    id=$(dc ps -aq web) || return 1
    if [[ -n "$id" ]]; then
      state=$("${DOCKER[@]}" inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}' "$id") || return 1
      [[ "$state" != 'running healthy' ]] || return 0
      case "$state" in exited*|dead*|*unhealthy) return 1 ;; esac
    fi
    sleep 2
    elapsed=$((elapsed+2))
  done
  return 1
}
