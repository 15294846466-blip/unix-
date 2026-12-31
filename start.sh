#!/usr/bin/env bash
# Works even when unzipping stripped the executable bits.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
source scripts/common.sh
restore_modes() {
  local file
  for file in init.sh analyze.sh deploy.sh check.sh run.sh start.sh scripts/{acceptance,generate-sample,install-cron,report,verify}.sh; do
    [[ -f "$file" && ! -L "$file" ]] || die "项目文件缺失或为链接 $file，请完整解压。"
    if [[ ! -x "$file" ]]; then
      chmod u+x "$file" && [[ -x "$file" ]] || die "不能执行 $file，请解压到自己可写且允许执行的目录。"
    fi
  done
}
usage() {
  cat <<'EOF'
用法　bash start.sh [--prepare | --check | --local | --cron | --help]
默认     初始化、部署、巡检。不会添加定时任务。
--prepare  补齐执行权限，按需提示终端验证，留给六步演示手动部署。
--check  仅做部署预检，不创建 .env 或启动容器。
--local  仅生成样例和两份报表，无需 Docker。
--cron   单独为已部署的项目配置当前账号的定时任务，须有服务器授权。
EOF
}
[[ $# -le 1 ]] || { usage >&2; exit 2; }
case "${1-}" in
  -h|--help) usage; exit 0 ;;
  --local) restore_modes; exec bash "$ROOT/run.sh" ;;
  --prepare|--check)
    mode=batch
    if [[ $1 == --prepare ]]; then restore_modes; mode=interactive; fi
    config="$ROOT/.env"
    if [[ ! -e "$config" && ! -L "$config" ]]; then config="$ROOT/.env.example"; fi
    load_env "$config"
    deploy_preflight "$mode"
    log "预检通过，端口 $WEB_PORT。尚未构建镜像或验证外部访问。"
    exit 0 ;;
  --cron) exec bash "$ROOT/scripts/install-cron.sh" ;;
  '') ;;
  *) usage >&2; exit 2 ;;
esac

restore_modes
bash "$ROOT/deploy.sh"
bash "$ROOT/check.sh"
load_env
printf '部署与巡检通过。服务器内部地址 http://127.0.0.1:%s/\n' "$WEB_PORT"
printf '浏览器请使用老师指定的服务器地址和端口 %s。定时任务需另行启用。\n' "$WEB_PORT"
