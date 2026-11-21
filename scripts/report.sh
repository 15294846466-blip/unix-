#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/scripts/common.sh"
if [[ $# -gt 0 ]]; then
  case "$1" in --help|-h) printf 'Usage: bash scripts/report.sh\nRegenerate the default report for cron.\n'; exit 0 ;; *) exit 2 ;; esac
fi
load_env
bash "$ROOT/analyze.sh" --log "$ROOT/data/logs/access.log" --top "$TOP_N" --out "$ROOT/out"
