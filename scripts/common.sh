#!/usr/bin/env bash
# Shared by deployment, checks and scheduled report generation.
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export LC_ALL=C
log() { printf '[%s] %s\n' "$(date '+%F %T%z')" "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
env_value() {
  awk -v key="$1" 'index($0,key "=")==1 {sub(/^[^=]*=/, ""); sub(/\r$/, ""); value=$0} END {print value}' "${2:-$ROOT/.env}"
}
load_env() {
  local config_file="${1:-$ROOT/.env}"
  [[ -f "$config_file" ]] || die 'Run init.sh before this command.'
  WEB_PORT=$(env_value WEB_PORT "$config_file")
  [[ "$WEB_PORT" =~ ^[0-9]+$ && ${#WEB_PORT} -le 5 ]] || die 'WEB_PORT must be an integer.'
  [[ "$WEB_PORT" -ge 1024 && "$WEB_PORT" -le 65535 ]] || die 'WEB_PORT must be between 1024 and 65535 for non-root Nginx.'
  DISK_THRESHOLD=$(env_value DISK_THRESHOLD "$config_file"); DISK_THRESHOLD=${DISK_THRESHOLD:-80}
  MEM_THRESHOLD=$(env_value MEM_THRESHOLD "$config_file"); MEM_THRESHOLD=${MEM_THRESHOLD:-90}
  DEPLOY_TIMEOUT=$(env_value DEPLOY_TIMEOUT "$config_file"); DEPLOY_TIMEOUT=${DEPLOY_TIMEOUT:-120}
  TOP_N=$(env_value TOP_N "$config_file"); TOP_N=${TOP_N:-10}
  COMPOSE_PROJECT_NAME=$(env_value COMPOSE_PROJECT_NAME "$config_file"); COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME:-logops}
  BIND_ADDRESS=$(env_value BIND_ADDRESS "$config_file"); BIND_ADDRESS=${BIND_ADDRESS:-0.0.0.0}
  for n in "$DISK_THRESHOLD" "$MEM_THRESHOLD"; do
    [[ "$n" =~ ^[0-9]+$ && ${#n} -le 3 && "$n" -le 100 ]] || die 'Thresholds must be integers from 0 to 100.'
  done
  [[ "$DEPLOY_TIMEOUT" =~ ^[1-9][0-9]*$ && ${#DEPLOY_TIMEOUT} -le 4 ]] || die 'Invalid DEPLOY_TIMEOUT.'
  [[ "$TOP_N" =~ ^[1-9][0-9]*$ && ${#TOP_N} -le 5 && "$TOP_N" -le 10000 ]] || die 'Invalid TOP_N.'
  [[ "$COMPOSE_PROJECT_NAME" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || die 'Invalid COMPOSE_PROJECT_NAME.'
  export WEB_PORT BIND_ADDRESS COMPOSE_PROJECT_NAME
}
docker_init() {
  local mode=${1:-batch}
  command -v docker >/dev/null 2>&1 || die 'Docker is missing.'
  DOCKER=(docker)
  if ! docker info >/dev/null 2>&1; then
    if [[ "$mode" == interactive && -t 0 && -t 2 ]] && command -v sudo >/dev/null &&
       ! sudo -n docker info >/dev/null 2>&1; then
      printf '%s\n' '当前账号无法直接访问 Docker。仅获准使用 sudo 时才在终端验证，未获准请按 Ctrl+C。' >&2
      sudo -v || die '管理员验证未通过，停止部署。'
    fi
    if command -v sudo >/dev/null 2>&1 && sudo -n docker info >/dev/null 2>&1; then
      DOCKER=(sudo -n '--preserve-env=LOGOPS_IMAGE,WEB_PORT,BIND_ADDRESS,COMPOSE_PROJECT_NAME' docker)
    else
      die '无法访问 Docker。请检查服务及账号权限。仅当老师允许时在当前终端执行 sudo -v 后重试。仅分析可用 bash start.sh --local。'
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

# Use the same checks for first deployment, the short entry point and retries.
deploy_preflight() {
  local tool matches id owner service published listeners own_port='' socket
  for tool in bash awk sed grep uniq wc od tr mv chmod cat mkdir rm curl sort date mktemp df free tee; do
    command -v "$tool" >/dev/null || die "缺少 $tool，完整演示请使用 Ubuntu。仅分析可用 bash start.sh --local"
  done
  if [[ -n "${DOCKER_HOST:-}" && "$DOCKER_HOST" != unix://* ]]; then
    die '请在目标服务器本机使用本地 Docker。'
  fi
  docker_init "${1:-batch}"
  socket=$("${DOCKER[@]}" context inspect --format '{{.Endpoints.docker.Host}}') || die 'Docker 上下文不可用。'
  [[ "$socket" == unix://* ]] || die '当前不是本地 Docker 套接字，请核对服务器。'
  matches=$("${DOCKER[@]}" ps -aq --no-trunc --filter "label=com.docker.compose.project=$COMPOSE_PROJECT_NAME") || die '不能读取容器列表。'
  for id in $matches; do
    owner=$("${DOCKER[@]}" inspect --format '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$id")
    service=$("${DOCKER[@]}" inspect --format '{{index .Config.Labels "com.docker.compose.service"}}' "$id")
    [[ "$owner" == "$ROOT" && "$service" == web ]] ||
      die "已存在其他目录或服务的同名项目 $COMPOSE_PROJECT_NAME，未接管。请联系老师确认环境。"
    published=$("${DOCKER[@]}" port "$id" 2>/dev/null) || die '不能核对容器端口。'
    if grep -Eq ":$WEB_PORT$" <<< "$published"; then own_port=$id; fi
  done
  if [[ -z "$own_port" ]]; then
    if command -v ss >/dev/null; then
      listeners=$(ss -H -ltn "sport = :$WEB_PORT") || die '不能确认监听端口。'
    elif [[ -r /proc/net/tcp ]]; then
      local files=(/proc/net/tcp)
      if [[ -r /proc/net/tcp6 ]]; then files+=(/proc/net/tcp6); fi
      listeners=$(awk -v p="$(printf '%04X' "$WEB_PORT")" '$4=="0A" && $2 ~ (":" p "$") {print $2}' "${files[@]}")
    else
      die '无法检查监听端口，请在 Linux 服务器核对。'
    fi
    published=$("${DOCKER[@]}" ps --format '{{.Ports}}') || die '不能读取已发布的端口。'
    if [[ -n "$listeners" ]] || grep -Eq ":$WEB_PORT->" <<< "$published"; then
      die "端口 $WEB_PORT 已占用。请老师确认端口分配，未停止其他服务。"
    fi
  fi
  log "Docker 与 Compose 可用，项目 $COMPOSE_PROJECT_NAME，端口 $WEB_PORT。"
}
