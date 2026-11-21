#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/common.sh
source "$ROOT/scripts/common.sh"
usage() { printf 'Usage: bash check.sh [--help]\nCheck disk, memory, web container, health and HTTP port.\n'; }
if [[ $# -gt 0 ]]; then
  case "$1" in --help|-h) usage; exit 0 ;; *) usage >&2; exit 2 ;; esac
fi
mkdir -p "$ROOT/out"
rc=0
alert() { log "ALERT: $*" | tee -a "$ROOT/out/alert.log" >&2; rc=1; }
load_env
command -v free >/dev/null || { alert 'free is unavailable; run this check on Linux or Windows WSL.'; exit 1; }
disk=$(df -P "$ROOT" | awk 'NR==2 {gsub(/%/,"",$5); print $5}')
mem=$(free | awk '/^Mem:/ {printf "%.0f", ($2-$7)/$2*100}')
[[ "$disk" -le "$DISK_THRESHOLD" ]] || alert "disk=$disk% threshold=$DISK_THRESHOLD%"
[[ "$mem" -le "$MEM_THRESHOLD" ]] || alert "memory=$mem% threshold=$MEM_THRESHOLD%"
if ! (docker_init) >/dev/null 2>&1; then
  alert 'Docker daemon unavailable or permission denied.'
  exit 1
fi
docker_init
id=$(dc ps -aq web) || { alert 'Unable to inspect Compose service.'; exit 1; }
if [[ -z "$id" ]]; then
  alert 'web container does not exist.'
else
  state=$("${DOCKER[@]}" inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}' "$id") || state='inspect-failed'
  [[ "$state" == 'running healthy' ]] || alert "web state=$state"
fi
if ! curl --fail --silent --show-error --max-time 5 "http://127.0.0.1:$WEB_PORT/healthz" > /dev/null 2>&1; then
  alert "HTTP port $WEB_PORT is unavailable."
fi
[[ "$rc" -ne 0 ]] || log "OK disk=$disk% memory=$mem% web=healthy port=$WEB_PORT"
exit "$rc"
