#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export LC_ALL=C
if [[ $# -gt 0 ]]; then
  case "$1" in --help|-h) printf 'Usage: bash scripts/install-cron.sh\nInstall/update current user cron: check every 5 minutes, report daily 01:00.\nRequires direct Docker access without interactive sudo.\n'; exit 0 ;; *) exit 2 ;; esac
fi
[[ "$ROOT" != *%* && "$ROOT" != *$'\n'* && "$ROOT" != *"'"* ]] || { echo 'Cron path cannot contain percent, newline or apostrophe.' >&2; exit 1; }
# A terminal sudo timestamp is not evidence that an unattended job can run.
source "$ROOT/scripts/common.sh"
load_env
command -v crontab >/dev/null || die '未安装 crontab，未写入任务。'
cron_path=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
clean=(env -i "HOME=$HOME" "PATH=$cron_path" LC_ALL=C)
"${clean[@]}" docker info >/dev/null 2>&1 ||
  die '定时任务无法直接访问 Docker。请老师指定已有权限的运行账号。未写入任务。'
"${clean[@]}" docker compose version >/dev/null 2>&1 || die '定时环境缺少 Compose。'
command -v pgrep >/dev/null && { pgrep -x cron >/dev/null || pgrep -x crond >/dev/null; } ||
  die '未确认 cron 正在运行，未写入任务。'
id=$("${clean[@]}" docker compose --project-directory "$ROOT" --env-file "$ROOT/.env" -p "$COMPOSE_PROJECT_NAME" -f "$ROOT/compose.yml" ps -q web)
[[ -n "$id" ]] || die '未找到已启动的 web，请先部署。'
owner=$("${clean[@]}" docker inspect --format '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$id")
[[ "$owner" == "$ROOT" ]] || die 'web 属于其他目录，未写入任务。'

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
read_table() {
  if ! crontab -l > "$1" 2>"$tmp/reason"; then
    grep -Eq '^no crontab for [^[:space:]]+$' "$tmp/reason" || die '无法读取现有定时任务，已停止。'
    : > "$1"
  fi
}
read_table "$tmp/old"
awk -v root="$ROOT" '
  /^# BEGIN LOGOPS$/ { if (seen++) exit 1; skip=1; next }
  /^# END LOGOPS$/ { if (!skip || count!=2) exit 1; skip=0; next }
  skip { if (!index($0,root "/check.sh") && !index($0,root "/scripts/report.sh")) exit 1; count++; next }
  {print}
  END { if (skip) exit 1 }' "$tmp/old" > "$tmp/rest" || die '已有其他项目或异常的 LOGOPS 任务，未覆盖。'
mkdir -p "$ROOT/out"
for file in alert.log deploy.log cron-check.log cron-report.log; do
  touch "$ROOT/out/$file"
  if [[ "$EUID" -eq 0 ]]; then chown --reference="$ROOT/out" "$ROOT/out/$file"; fi
done
{
  cat "$tmp/rest"
  printf '# BEGIN LOGOPS\n'
  printf "*/5 * * * * /usr/bin/env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash '%s/check.sh' >> '%s/out/cron-check.log' 2>&1\n" "$ROOT" "$ROOT"
  printf "0 1 * * * /usr/bin/env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash '%s/scripts/report.sh' >> '%s/out/cron-report.log' 2>&1\n" "$ROOT" "$ROOT"
  printf '# END LOGOPS\n'
} > "$tmp/new"
read_table "$tmp/current"
cmp -s "$tmp/old" "$tmp/current" || die '定时任务刚被改动，请重新检查。'
if ! cmp -s "$tmp/new" "$tmp/old"; then crontab "$tmp/new"; fi
crontab -l > "$tmp/verify"
cmp -s "$tmp/new" "$tmp/verify" || die '定时任务回读不一致，请核实。'
printf 'Installed LOGOPS cron entries for current user.\n'
