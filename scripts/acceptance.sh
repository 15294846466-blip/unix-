#!/usr/bin/env bash
# Collect repeatable checks without stopping/rebuilding the deployed service.
set -euo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
usage() {
  printf '%s\n' 'Usage: bash scripts/acceptance.sh [--local] [--out DIR] [--help]' \
    'Default: Linux analysis + Docker/HTTP/read-only mount checks.' \
    '--local: analysis checks only; no Docker requirement.' \
    'Writes checks.log, results.csv and a sample-report directory.' \
    'Does not test fault injection, rollback, cron execution or team answers.'
}
local_mode=0
OUT="$ROOT/out/acceptance-$(date '+%Y%m%d-%H%M%S')-$$"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --local) local_mode=1; shift ;;
    --out) [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || { usage >&2; exit 2; }; OUT=$2; shift 2 ;;
    *) usage >&2; exit 2 ;;
  esac
done
umask 077
mkdir -p "$OUT" || { echo 'Cannot create output directory.' >&2; exit 1; }
OUT=$(cd -- "$OUT" && pwd)
[[ ! -e "$OUT/checks.log" && ! -e "$OUT/results.csv" ]] || { echo 'Output already contains an acceptance run; choose a new directory.' >&2; exit 1; }
LOG="$OUT/checks.log"
RESULTS="$OUT/results.csv"
printf 'check,status\n' > "$RESULTS"
printf 'Logops acceptance %s\nPlatform: %s\nMode: %s\n' "$(date '+%FT%T%z')" "$(uname -srm)" "$local_mode" > "$LOG"
passed=0
failed=0
run_check() {
  local name=$1
  shift
  printf '\nCHECK %s\n' "$name" >> "$LOG"
  if "$@" >> "$LOG" 2>&1; then
    passed=$((passed+1)); printf '%s,PASS\n' "$name" >> "$RESULTS"; printf 'PASS %s\n' "$name"
  else
    failed=$((failed+1)); printf '%s,FAIL\n' "$name" >> "$RESULTS"; printf 'FAIL %s (see checks.log)\n' "$name" >&2
  fi
}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/logops-acceptance.XXXXXX")
trap 'rm -rf -- "${tmp:-}"' EXIT
init_args=(bash "$ROOT/init.sh")
[[ "$local_mode" -eq 0 ]] || init_args+=(--local)
if ! "${init_args[@]}" >> "$LOG" 2>&1; then
  printf 'initialization,FAIL\n' >> "$RESULTS"
  printf 'Initialization failed; see %s\n' "$LOG" >&2
  exit 1
fi
cp "$ROOT/.env" "$tmp/env.before"
run_check repeat-initialization "${init_args[@]}"
run_check configuration-unchanged cmp -s "$tmp/env.before" "$ROOT/.env"
run_check analysis-regression bash "$ROOT/scripts/verify.sh"
mkdir -p "$tmp/sample/scripts"
cp "$ROOT/scripts/generate-sample.sh" "$tmp/sample/scripts/"
run_check generate-100000-sample bash "$tmp/sample/scripts/generate-sample.sh" --lines 100000
run_check analyze-sample bash "$ROOT/analyze.sh" --log "$tmp/sample/data/logs/access.log" --top 10 --out "$OUT/sample-report"
sample_metrics() {
  local csv="$OUT/sample-report/summary.csv" expected
  [[ -f "$csv" ]] || return 1
  tr -d '\r' < "$csv" > "$tmp/metrics"
  for expected in 'overview,total_requests,100000' 'overview,unique_ips,1000' 'overview,5xx_total,10000' 'status,"200",85000' 'status,"404",5000' 'status,"500",5000' 'status,"502",5000'; do
    grep -Fx "$expected" "$tmp/metrics" > /dev/null || return 1
  done
  printf 'All seven expected sample counts match.\n'
}
run_check independent-sample-counts sample_metrics

if [[ "$local_mode" -eq 0 ]]; then
  # shellcheck source=scripts/common.sh
  source "$ROOT/scripts/common.sh"
  load_env
  if ! (docker_init) >> "$LOG" 2>&1; then
    printf 'docker-access,FAIL\n' >> "$RESULTS"
    echo 'Docker unavailable. If required run sudo -v, then retry with a new output directory.' >&2
    exit 1
  fi
  docker_init
  run_check compose-config dc config --quiet
  run_check live-inspection bash "$ROOT/check.sh"
  id=$(dc ps -aq web) || id=''
  if [[ -z "$id" || "$id" == *$'\n'* ]]; then
    printf 'single-web-container,FAIL\n' >> "$RESULTS"
    echo 'Expected one web container; deploy first.' >&2
    exit 1
  fi
  nonroot() { local user; user=$(dc exec -T web whoami) || return 1; printf 'Container user: %s\n' "$user"; [[ -n "$user" && "$user" != root ]]; }
  small_image() {
    local image size
    image=$("${DOCKER[@]}" inspect --format '{{.Image}}' "$id") || return 1
    size=$("${DOCKER[@]}" image inspect --format '{{.Size}}' "$image") || return 1
    printf 'Image bytes: %s\n' "$size"
    [[ "$size" =~ ^[0-9]+$ && "$size" -lt 300000000 ]]
  }
  readonly_mounts() {
    "${DOCKER[@]}" inspect --format '{{range .Mounts}}{{printf "%s\t%s\t%t\n" .Source .Destination .RW}}{{end}}' "$id" > "$tmp/mounts" || return 1
    cat "$tmp/mounts"
    awk -F '\t' -v root="$ROOT" '
      $1==root"/data/logs" && $2=="/input-logs" && $3=="false" {a=1}
      $1==root"/out" && $2=="/reports" && $3=="false" {b=1}
      $1==root"/conf" && $2=="/etc/nginx/templates" && $3=="false" {c=1}
      END {exit !(a && b && c)}' "$tmp/mounts"
  }
  live_csv() {
    curl --fail --silent --show-error --max-time 10 "http://127.0.0.1:$WEB_PORT/reports/summary.csv" > "$tmp/live.csv" || return 1
    tr -d '\r' < "$tmp/live.csv" | grep -E '^overview,total_requests,[0-9]+$' > /dev/null
  }
  run_check nonroot-user nonroot
  run_check image-below-300MB small_image
  run_check readonly-bind-mounts readonly_mounts
  run_check published-csv live_csv
else
  printf 'docker-http-mounts,SKIP_LOCAL_MODE\n' >> "$RESULTS"
fi
printf '\nSUMMARY passed=%s failed=%s\nManual checks: stop/restore, restart persistence, rollback, cron, clean deployment timing, Excel, Windows and group answers remain separate.\n' "$passed" "$failed" | tee -a "$LOG"
printf 'Evidence directory: %s\n' "$OUT"
[[ "$failed" -eq 0 ]]
