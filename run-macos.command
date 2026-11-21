#!/usr/bin/env bash
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
bash "$ROOT/run.sh"
rc=$?
printf '\n退出码: %s\n' "$rc"
if [[ -t 0 ]]; then
  read -r -p '按回车关闭窗口… '
fi
exit "$rc"
