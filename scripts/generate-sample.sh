#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
usage() {
  cat <<'EOF'
用法: bash ./scripts/generate-sample.sh [--lines 正整数] [--out 文件] [--help]
生成可复现的 nginx combined 格式合成日志，默认 100000 行。
默认文件: data/logs/access.log；文件已存在时跳过，不覆盖。
相对输出路径基于当前工作目录。
EOF
}
fail_arg() { printf '参数错误: %s\n' "$*" >&2; usage >&2; exit 2; }
lines=100000
dest="$ROOT/data/logs/access.log"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --lines|--out)
      [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || fail_arg "$1 缺少值"
      if [[ "$1" == --lines ]]; then lines=$2; else dest=$2; fi
      shift 2 ;;
    *) fail_arg "未知参数 $1" ;;
  esac
done
[[ "$lines" =~ ^[1-9][0-9]*$ && ${#lines} -le 7 ]] || fail_arg '--lines 需要 1 至 1000000 的整数'
[[ "$lines" -le 1000000 ]] || fail_arg '--lines 最大为 1000000'
[[ ! -e "$dest" && ! -L "$dest" ]] || { printf '日志已存在，跳过: %s\n' "$dest"; exit 0; }
mkdir -p -- "$(dirname -- "$dest")"
tmp=$(mktemp "$(dirname -- "$dest")/.sample.XXXXXX")
trap 'rm -f -- "${tmp:-}"' EXIT
awk -v n="$lines" 'BEGIN {
  split("/ /courses /linux /docker /shell /login /api/health /assets/app.css /report /missing", urls, " ")
  for (i=0; i<n; i++) {
    ip=sprintf("10.0.%d.%d", int((i%1000)/250), (i%250)+1)
    status=(i%20==0 ? 500 : (i%20==1 ? 502 : (i%20==2 ? 404 : 200)))
    printf "%s - - [01/Nov/2026:%02d:%02d:%02d +0800] \"GET %s HTTP/1.1\" %d 512 \"-\" \"logops-sample/1.0\"\n", ip, int(i/3600)%24, int(i/60)%60, i%60, urls[(i%10)+1], status
  }
}' > "$tmp"
if (set -o noclobber; cat "$tmp" > "$dest") 2>/dev/null; then
  printf '已生成 %s 行合成日志: %s\n' "$lines" "$dest"
else
  printf '错误: 无法创建日志，目标可能已存在: %s\n' "$dest" >&2
  exit 1
fi
