#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
usage() {
  cat <<'EOF'
用法: bash ./analyze.sh --log 文件 [--top 正整数] [--out 目录] [--help]
分析 nginx/Apache common 或 combined 格式的未压缩访问日志。
--log  必填，原始日志文件
--top  TOP URL 数量，默认 10，范围 1 至 10000
--out  输出目录，默认项目 out；相对路径基于当前工作目录
输出 report.md 和 UTF-8 summary.csv。空行忽略；格式错误则退出 1。
URL 按原始请求目标统计（含查询串）；小时采用日志中记录的本地时间。
EOF
}
fail() { printf '错误: %s\n' "$*" >&2; exit 1; }
fail_arg() { printf '参数错误: %s\n' "$*" >&2; usage >&2; exit 2; }
LOG=''
TOP=10
OUT="$ROOT/out"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --log|--top|--out)
      [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || fail_arg "$1 缺少值"
      case "$1" in --log) LOG=$2 ;; --top) TOP=$2 ;; --out) OUT=$2 ;; esac
      shift 2 ;;
    *) fail_arg "未知参数 $1" ;;
  esac
done
[[ -n "$LOG" ]] || fail_arg '必须指定 --log'
[[ "$TOP" =~ ^[1-9][0-9]*$ && ${#TOP} -le 5 ]] || fail_arg '--top 需要 1 至 10000 的整数'
[[ "$TOP" -le 10000 ]] || fail_arg '--top 最大为 10000'
[[ -f "$LOG" && -r "$LOG" ]] || fail "日志不存在、不是普通文件或不可读: $LOG"
for c in awk sort mktemp mv date chmod; do
  command -v "$c" >/dev/null 2>&1 || fail "缺少依赖: $c"
done
mkdir -p -- "$OUT"
OUT=$(cd -- "$OUT" && pwd)
for name in report.md summary.csv; do
  [[ ! -d "$OUT/$name" ]] || fail "输出目标是目录: $OUT/$name"
  [[ ! -e "$OUT/$name" || ! "$LOG" -ef "$OUT/$name" ]] || fail '输入日志不能同时作为报表输出'
done
tmp=$(mktemp -d "$OUT/.analyze.XXXXXX")
trap 'rm -rf -- "${tmp:-}"' EXIT
for name in totals urls statuses errors hours; do : > "$tmp/$name"; done
if ! awk -v dir="$tmp" '
BEGIN {
  split("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", names, " ")
  for (i=1;i<=12;i++) months[names[i]]=i
}
/^[[:space:]]*$/ { next }
{
  split($0, q, "\"")
  prefix=split(q[1], p, /[[:space:]]+/)
  request=split(q[2], r, /[[:space:]]+/)
  rest=q[3]; sub(/^[[:space:]]+/, "", rest); split(rest, s, /[[:space:]]+/)
  stamp=p[4]; sub(/^\[/, "", stamp); split(stamp, t, /[\/:]/)
  if (prefix!=6 || p[5] !~ /^[+-][0-9][0-9][0-9][0-9]\]$/ ||
      request!=3 || r[3] !~ /^HTTP\/[0-9.]+$/ ||
      s[1] !~ /^[1-5][0-9][0-9]$/ || s[2] !~ /^([0-9]+|-)$/ ||
      t[1] !~ /^[0-9][0-9]$/ || t[1]<1 || t[1]>31 || !(t[2] in months) ||
      t[3] !~ /^[0-9][0-9][0-9][0-9]$/ ||
      t[4] !~ /^[0-9][0-9]$/ || t[4]>23 ||
      t[5] !~ /^[0-9][0-9]$/ || t[5]>59 ||
      t[6] !~ /^[0-9][0-9]$/ || t[6]>59) {
    bad++; if (bad<=5) print "无法解析日志，第 " NR " 行" > "/dev/stderr"
    next
  }
  total++; ips[p[1]]=1; urls[r[2]]++; statuses[s[1]]++
  if (s[1] ~ /^5/) { errors[s[1] "\t" r[2]]++; five++ }
  hour=sprintf("%04d-%02d-%02d %02d:00", t[3],months[t[2]],t[1],t[4]); hours[hour]++
}
END {
  if (bad) { print "日志格式错误共 " bad " 行；未更新报表" > "/dev/stderr"; exit 1 }
  for (ip in ips) unique++
  printf "%d\t%d\t%d\n", total,unique,five > (dir "/totals")
  for (u in urls) printf "%d\t%s\n", urls[u],u > (dir "/urls")
  for (code in statuses) printf "%s\t%d\n",code,statuses[code] > (dir "/statuses")
  for (e in errors) printf "%s\t%d\n",e,errors[e] > (dir "/errors")
  for (h in hours) printf "%s\t%d\n",h,hours[h] > (dir "/hours")
}' < "$LOG"; then
  fail '分析失败，请检查日志格式（支持 common / combined 格式）'
fi
sort -t $'\t' -k1,1nr -k2,2 "$tmp/urls" | awk -v n="$TOP" 'NR<=n' > "$tmp/top"
sort "$tmp/statuses" > "$tmp/status_sorted"
sort "$tmp/errors" > "$tmp/error_sorted"
sort "$tmp/hours" > "$tmp/hour_sorted"
IFS=$'\t' read -r total unique five < "$tmp/totals"
{
  printf '# 访问日志分析报告\n\n'
  printf '生成时间：%s\n\n' "$(date '+%F %T %z')"
  printf '统计口径：忽略空行，拒绝格式错误行；URL 含查询串；小时按日志本地时间统计，不转换时区。\n\n'
  printf '## 总请求数\n\n%s\n\n## 独立 IP 数\n\n%s\n\n' "$total" "$unique"
  printf '## TOP %s URL\n\n| 请求数 | URL |\n| ---: | --- |\n' "$TOP"
  awk -F '\t' '{gsub(/&/,"\\&amp;",$2); gsub(/</,"\\&lt;",$2); gsub(/>/,"\\&gt;",$2); gsub(/\|/,"\\&#124;",$2); printf "| %s | %s |\n",$1,$2}' "$tmp/top"
  printf '\n## 状态码分布\n\n| 状态码 | 请求数 |\n| --- | ---: |\n'
  awk -F '\t' '{printf "| %s | %s |\n",$1,$2}' "$tmp/status_sorted"
  printf '\n## 5xx 明细\n\n总计：%s\n\n| 状态码 | URL | 请求数 |\n| --- | --- | ---: |\n' "$five"
  awk -F '\t' '{gsub(/&/,"\\&amp;",$2); gsub(/</,"\\&lt;",$2); gsub(/>/,"\\&gt;",$2); gsub(/\|/,"\\&#124;",$2); printf "| %s | %s | %s |\n",$1,$2,$3}' "$tmp/error_sorted"
  printf '\n## 按小时请求趋势\n\n无请求的小时不列出。\n\n| 小时 | 请求数 |\n| --- | ---: |\n'
  awk -F '\t' '{printf "| %s | %s |\n",$1,$2}' "$tmp/hour_sorted"
} > "$tmp/report.md"
{
  printf '\357\273\277section,item,count\r\n'
  printf 'overview,total_requests,%s\r\noverview,unique_ips,%s\r\noverview,5xx_total,%s\r\n' "$total" "$unique" "$five"
  awk -F '\t' '
  function csv(s) { gsub(/"/,"\"\"",s); return "\"" s "\"" }
  FILENAME==ARGV[1] { printf "top_url,%s,%s\r\n",csv($2),$1 }
  FILENAME==ARGV[2] { printf "status,%s,%s\r\n",csv($1),$2 }
  FILENAME==ARGV[3] { printf "5xx_detail,%s,%s\r\n",csv($1 " " $2),$3 }
  FILENAME==ARGV[4] { printf "hourly,%s,%s\r\n",csv($1),$2 }
  ' "$tmp/top" "$tmp/status_sorted" "$tmp/error_sorted" "$tmp/hour_sorted"
} > "$tmp/summary.csv"
# Reports are published through the read-only Web mount. Set their public-read
# mode explicitly; the private input and .env keep their existing permissions.
chmod 644 "$tmp/report.md" "$tmp/summary.csv"
mv -f -- "$tmp/report.md" "$OUT/report.md"
mv -f -- "$tmp/summary.csv" "$OUT/summary.csv"
printf '分析完成：请求 %s，独立 IP %s，5xx %s\n报告: %s/report.md\nCSV: %s/summary.csv\n' "$total" "$unique" "$five" "$OUT" "$OUT"
