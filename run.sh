#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ $# -gt 0 ]]; then
  case "$1" in
    --help|-h) printf '用法: bash ./run.sh\n初始化本地环境、准备样例并生成报表。\n'; exit 0 ;;
    *) printf '用法: bash ./run.sh [--help]\n' >&2; exit 2 ;;
  esac
fi
bash "$ROOT/init.sh" --local
bash "$ROOT/scripts/generate-sample.sh"
bash "$ROOT/analyze.sh" --log "$ROOT/data/logs/access.log" --out "$ROOT/out"
