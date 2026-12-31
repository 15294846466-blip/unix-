#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if [[ $# -gt 0 ]]; then
  case "$1" in --help|-h) printf 'Usage: bash scripts/install-cron.sh\nInstall/update current user cron: check every 5 minutes, report daily 01:00.\nFor privileged Docker use sudo bash scripts/install-cron.sh.\n'; exit 0 ;; *) exit 2 ;; esac
fi
[[ "$ROOT" != *%* && "$ROOT" != *$'\n'* && "$ROOT" != *"'"* ]] || { echo 'Cron path cannot contain percent, newline or apostrophe.' >&2; exit 1; }
mkdir -p "$ROOT/out"
for file in alert.log deploy.log cron-check.log cron-report.log; do
  touch "$ROOT/out/$file"
  if [[ "$EUID" -eq 0 ]]; then chown --reference="$ROOT/out" "$ROOT/out/$file"; fi
done
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
crontab -l > "$tmp" 2>/dev/null || :
awk '/^# BEGIN LOGOPS$/{skip=1;next} /^# END LOGOPS$/{skip=0;next} !skip' "$tmp" > "$tmp.clean"
mv "$tmp.clean" "$tmp"
{
  cat "$tmp"
  printf '# BEGIN LOGOPS\n'
  printf "*/5 * * * * /usr/bin/env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash '%s/check.sh' >> '%s/out/cron-check.log' 2>&1\n" "$ROOT" "$ROOT"
  printf "0 1 * * * /usr/bin/env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash '%s/scripts/report.sh' >> '%s/out/cron-report.log' 2>&1\n" "$ROOT" "$ROOT"
  printf '# END LOGOPS\n'
} | crontab -
printf 'Installed LOGOPS cron entries for current user.\n'
