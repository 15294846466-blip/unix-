#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if [[ $# -gt 0 ]]; then
  case "$1" in
    --help|-h) printf '用法: bash ./scripts/verify.sh\n在临时目录核对指标、参数与幂等性。\n'; exit 0 ;;
    *) printf '用法: bash ./scripts/verify.sh [--help]\n' >&2; exit 2 ;;
  esac
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/logops-test.XXXXXX")
trap 'rm -rf -- "${tmp:-}"' EXIT
project="$tmp/中文 project"
mkdir -p "$project/scripts"
cp "$ROOT/init.sh" "$ROOT/analyze.sh" "$ROOT/.env.example" "$project/"
cp "$ROOT/scripts/generate-sample.sh" "$project/scripts/"
passed=0
ok() { passed=$((passed+1)); printf 'PASS %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }
expect_exit() {
  local expected=$1
  shift
  local actual=0
  "$@" > "$tmp/stdout" 2> "$tmp/stderr" || actual=$?
  [[ "$actual" -eq "$expected" ]] || fail "预期退出 $expected，实际 $actual: $*"
}
bash "$project/init.sh" --local > "$tmp/init1"
cp "$project/.env" "$tmp/env.before"
bash "$project/init.sh" --local > "$tmp/init2"
cmp "$project/.env" "$tmp/env.before" || fail '.env 被覆盖'
grep -q '已存在，跳过' "$tmp/init2" || fail '缺少幂等提示'
grep -Eq '^APP_PASSWORD=[0-9a-f]{48}$' "$project/.env" || fail '随机密码格式错误'
ok '初始化幂等、随机密码、中文和空格路径'
expect_exit 0 bash "$project/init.sh" --help
expect_exit 2 bash "$project/init.sh" --unknown
expect_exit 0 bash "$project/analyze.sh" --help
expect_exit 2 bash "$project/analyze.sh"
expect_exit 2 bash "$project/analyze.sh" --log
expect_exit 2 bash "$project/analyze.sh" --log x --top 0
expect_exit 2 bash "$project/analyze.sh" --log x --top 10001
expect_exit 1 bash "$project/analyze.sh" --log "$tmp/missing"
expect_exit 2 bash "$project/scripts/generate-sample.sh" --lines 0
ok '帮助、缺参、非法参数、缺失文件退出码'
cat > "$tmp/access sample.log" <<'EOF'
10.0.0.1 - - [01/Nov/2026:00:00:00 +0800] "GET /a HTTP/1.1" 200 100 "-" "demo"
10.0.0.1 - - [01/Nov/2026:00:10:00 +0800] "GET /a HTTP/1.1" 500 100 "-" "demo"
10.0.0.2 - - [01/Nov/2026:01:00:00 +0800] "GET /b HTTP/1.1" 502 100 "-" "demo"
10.0.0.3 - - [02/Nov/2026:00:00:00 +0800] "GET /a HTTP/1.1" 404 100

10.0.0.2 - - [02/Nov/2026:00:10:00 +0800] "GET /c?q=1,2 HTTP/1.1" 200 100
EOF
bash "$project/analyze.sh" --log "$tmp/access sample.log" --top 2 --out "$tmp/报告 output" > /dev/null
cat > "$tmp/expected.csv" <<'EOF'
section,item,count
overview,total_requests,5
overview,unique_ips,3
overview,5xx_total,2
top_url,"/a",3
top_url,"/b",1
status,"200",2
status,"404",1
status,"500",1
status,"502",1
5xx_detail,"500 /a",1
5xx_detail,"502 /b",1
hourly,"2026-11-01 00:00",2
hourly,"2026-11-01 01:00",1
hourly,"2026-11-02 00:00",2
EOF
dd if="$tmp/报告 output/summary.csv" bs=1 skip=3 2>/dev/null | tr -d '\r' > "$tmp/actual.csv"
diff -u "$tmp/expected.csv" "$tmp/actual.csv" || fail '六类指标不匹配'
[[ $(grep -c '^## ' "$tmp/报告 output/report.md") -eq 6 ]] || fail '报告缺少指标'
ok '六类指标、跨日期小时、TOP 截取与排序、common/combined、空行'
bash "$project/analyze.sh" --log "$tmp/access sample.log" --top 10 --out "$tmp/csv" > /dev/null
grep -q 'top_url,"/c?q=1,2",1' "$tmp/csv/summary.csv" || fail 'CSV 含逗号字段未正确引用'
ok 'CSV 对包含逗号的 URL 正确引用'
cp "$tmp/报告 output/report.md" "$tmp/report.before"
cp "$tmp/报告 output/summary.csv" "$tmp/summary.before"
printf 'malformed log\n' > "$tmp/bad.log"
expect_exit 1 bash "$project/analyze.sh" --log "$tmp/bad.log" --out "$tmp/报告 output"
cmp "$tmp/报告 output/report.md" "$tmp/report.before" || fail '坏日志改写了 Markdown'
cmp "$tmp/报告 output/summary.csv" "$tmp/summary.before" || fail '坏日志改写了 CSV'
ok '格式错误返回 1，原有报表不变'
: > "$tmp/empty.log"
bash "$project/analyze.sh" --log "$tmp/empty.log" --out "$tmp/empty" > /dev/null
grep -q '^overview,total_requests,0' "$tmp/empty/summary.csv" || fail '空日志总数错误'
grep -q '^overview,unique_ips,0' "$tmp/empty/summary.csv" || fail '空日志 IP 错误'
grep -q '^overview,5xx_total,0' "$tmp/empty/summary.csv" || fail '空日志 5xx 错误'
ok '空日志生成零值报表'
bash "$project/scripts/generate-sample.sh" --lines 100000 > /dev/null
cp "$project/data/logs/access.log" "$tmp/sample.before"
bash "$project/scripts/generate-sample.sh" --lines 1 > /dev/null
cmp "$project/data/logs/access.log" "$tmp/sample.before" || fail '已有日志被覆盖'
[[ $(wc -l < "$project/data/logs/access.log" | tr -d ' ') -eq 100000 ]] || fail '样例行数错误'
bash "$project/analyze.sh" --log "$project/data/logs/access.log" --out "$tmp/large" > /dev/null
for expected in 'overview,total_requests,100000' 'overview,unique_ips,1000' 'overview,5xx_total,10000' 'status,"200",85000' 'status,"404",5000' 'status,"500",5000' 'status,"502",5000'; do
  grep -q "^$expected" "$tmp/large/summary.csv" || fail "10 万行样例不匹配: $expected"
done
ok '10 万行分析及样例生成幂等'
(umask 077; bash "$project/analyze.sh" --log "$project/data/logs/access.log" --out "$tmp/restricted") > /dev/null
file_mode() {
  if [[ $(uname -s) == Darwin ]]; then stat -f '%Lp' "$1"; else stat -c '%a' -- "$1"; fi
}
for name in report.md summary.csv; do
  permissions=$(file_mode "$tmp/restricted/$name")
  [[ "$permissions" == 644 ]] || fail "严格 umask 下的报表不可供非 root 展示: $name"
done
[[ $(file_mode "$project/.env") == 600 ]] || fail '.env 不再是私有权限'
ok 'umask 077 下报告可供展示，.env 仍为私有权限'
printf '\n全部 %s 组自检通过。\n' "$passed"
