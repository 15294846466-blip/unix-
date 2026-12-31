#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/common.sh
source "$ROOT/scripts/common.sh"
usage() { printf 'Usage: bash deploy.sh [--log FILE] [--help]\nBuild, start, wait for healthy, generate reports; rollback on failure.\n'; }
LOG="$ROOT/data/logs/access.log"
custom_log=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --log) [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || { usage >&2; exit 2; }; LOG=$2; custom_log=1; shift 2 ;;
    *) usage >&2; exit 2 ;;
  esac
done
bash "$ROOT/init.sh"
load_env
docker_init
command -v curl >/dev/null || die 'curl is required.'
if [[ ! -f "$LOG" && "$custom_log" -eq 0 ]]; then bash "$ROOT/scripts/generate-sample.sh"; fi
[[ -f "$LOG" && -r "$LOG" ]] || die "Unreadable log: $LOG"
mkdir "$ROOT/out/.deploy.lock" 2>/dev/null || die 'A deployment is already active (out/.deploy.lock).'
backup=$(mktemp -d "$ROOT/out/.rollback.XXXXXX")
old_image=''
old_running=0
touched=0
success=0
old_id=$(dc ps -aq web)
if [[ -n "$old_id" ]]; then
  old_image=$("${DOCKER[@]}" inspect --format '{{.Image}}' "$old_id")
  [[ $("${DOCKER[@]}" inspect --format '{{.State.Running}}' "$old_id") != true ]] || old_running=1
fi
for name in report.md summary.csv; do
  [[ ! -f "$ROOT/out/$name" ]] || cp "$ROOT/out/$name" "$backup/$name"
done
cleanup() {
  local rc=$?
  trap - EXIT INT TERM
  if [[ "$success" -ne 1 ]]; then
    log 'Deployment failed; rolling back.' >&2
    dc logs --no-color --tail 60 web >> "$ROOT/out/deploy.log" 2>&1 || true
    if [[ "$touched" -eq 1 ]]; then
      if [[ -d "$ROOT/out/.last-good-conf" ]]; then
        cp -R "$ROOT/conf" "$ROOT/out/.failed-conf-$(date +%Y%m%d%H%M%S)" || true
        cp "$ROOT/out/.last-good-conf/default.conf.template" "$ROOT/conf/default.conf.template" || true
      fi
      if [[ -n "$old_image" ]]; then
        export LOGOPS_IMAGE="$old_image"
        if dc up -d --no-build --force-recreate web; then
          if [[ "$old_running" -eq 1 ]]; then
            wait_healthy || log 'ERROR: previous container did not become healthy; inspect out/deploy.log.' >&2
          else
            dc stop web || true
          fi
        else
          log 'ERROR: rollback failed; inspect out/deploy.log.' >&2
        fi
      else
        dc down --remove-orphans || true
      fi
    fi
    for name in report.md summary.csv; do
      if [[ -f "$backup/$name" ]]; then
        # Root cron can own the previous file; replace the directory entry rather
        # than opening that file for writing as the interactive user.
        mv -f -- "$backup/$name" "$ROOT/out/$name" || log "ERROR: could not restore $name" >&2
      else
        rm -f "$ROOT/out/$name"
      fi
    done
    rc=1
  fi
  rm -rf -- "$backup"
  rmdir "$ROOT/out/.deploy.lock" || true
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
dc config --quiet
LOGOPS_IMAGE="logops-web:release-$(date +%Y%m%d%H%M%S)-$$"
export LOGOPS_IMAGE
log 'Building image...'
dc build web
touched=1
log 'Starting service...'
dc up -d --no-build --force-recreate web
wait_healthy || die 'Service failed its health check.'
log 'Generating report...'
bash "$ROOT/analyze.sh" --log "$LOG" --top "$TOP_N" --out "$ROOT/out"
curl --fail --silent --show-error --max-time 5 "http://127.0.0.1:$WEB_PORT/reports/summary.csv" > /dev/null
mkdir -p "$ROOT/out/.last-good-conf"
cp "$ROOT/conf/default.conf.template" "$ROOT/out/.last-good-conf/default.conf.template"
"${DOCKER[@]}" image tag "$LOGOPS_IMAGE" logops-web:current
success=1
log "Deployment successful: http://127.0.0.1:$WEB_PORT/"
dc ps
