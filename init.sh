#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
usage() {
  cat <<'EOF'
用法: bash ./init.sh [--local] [--help]
默认检查 Bash、文本工具、Docker 和 Compose v2。
--local  仅初始化本地分析环境，跳过 Docker 检查。
EOF
}
log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }
fail() { printf '错误: %s\n' "$*" >&2; exit 1; }
local_mode=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --local) local_mode=1; shift ;;
    --help|-h) usage; exit 0 ;;
    *) printf '参数错误: %s\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done
for c in bash awk sed grep sort uniq wc od tr mktemp mv chmod cat mkdir rm; do
  command -v "$c" >/dev/null 2>&1 || fail "缺少依赖: $c"
done
if [[ "$local_mode" -eq 0 ]]; then
  command -v docker >/dev/null 2>&1 || fail '缺少依赖: docker；仅运行日志分析请使用 bash ./init.sh --local'
  docker compose version >/dev/null 2>&1 || fail '缺少 docker compose v2'
else
  log '本地分析模式，跳过 Docker 与 Compose 检查'
fi
mkdir -p "$ROOT/data/logs" "$ROOT/out" "$ROOT/conf"
if [[ "$local_mode" -eq 0 ]]; then
  # These two templates and the published report directory must be readable by
  # the non-root container even when the checkout was created with umask 077.
  # Do not widen .env or input-log permissions.
  chmod 755 "$ROOT/conf" "$ROOT/out"
  for config in nginx.conf default.conf.template; do
    [[ -f "$ROOT/conf/$config" ]] || fail "缺少配置: conf/$config"
    chmod 644 "$ROOT/conf/$config"
  done
fi
if [[ -e "$ROOT/.env" || -L "$ROOT/.env" ]]; then
  log '.env 已存在，跳过'
else
  [[ -f "$ROOT/.env.example" ]] || fail '找不到 .env.example'
  umask 077
  tmp=$(mktemp "$ROOT/.env.tmp.XXXXXX")
  trap 'rm -f -- "${tmp:-}"' EXIT
  password=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
  [[ ${#password} -eq 48 ]] || fail '随机密码生成失败'
  sed "s/__GENERATE__/$password/" "$ROOT/.env.example" > "$tmp"
  chmod 600 "$tmp"
  if (set -o noclobber; cat "$tmp" > "$ROOT/.env") 2>/dev/null; then
    log '.env 已生成（含随机密码，权限 600）'
  else
    [[ -f "$ROOT/.env" ]] || fail '.env 创建失败'
    log '.env 已存在，跳过'
  fi
fi
log '初始化完成'
