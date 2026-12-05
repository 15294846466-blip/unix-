# 初始化与日志分析验收记录

2026 年 12 月 5 日，在 macOS 上从小组 GitHub 仓库新克隆源码（版本 `380db32`），使用 Bash 完成本地初始化和分析验证。输入为项目脚本生成的 100,000 行合成访问日志。本次验收范围为本地模式。

## 初始化

```bash
bash init.sh --local
shasum -a 256 .env
bash init.sh --local
shasum -a 256 .env
```

第一次运行创建了 `.env`，脚本显示权限为 600。第二次运行显示「.env 已存在，跳过」，前后 SHA-256 校验值一致，说明已有配置内容保持不变。

## 分析与独立核对

```bash
bash scripts/generate-sample.sh --lines 100000
bash analyze.sh --log data/logs/access.log --top 10 --out out
head -n 4 out/summary.csv
wc -l < data/logs/access.log
awk '{print $1}' data/logs/access.log | sort -u | wc -l
awk '$9 ~ /^5[0-9][0-9]$/ {n++} END {print n+0}' data/logs/access.log
```

| 指标 | 脚本输出 | 从合成日志独立核对 |
| --- | ---: | ---: |
| 总请求数 | 100,000 | 100,000 |
| 独立 IP 数 | 1,000 | 1,000 |
| 5xx 响应数 | 10,000 | 10,000 |

这份样例每行对应一次有效请求，所以可以用行数核对请求数。读取第一字段并去重得到独立 IP 数，筛选第九字段中 500 到 599 的状态码得到 5xx 响应数。

程序生成了 `out/report.md` 和 `out/summary.csv`。Markdown 报表展示总请求数、独立 IP 数、热门 URL、状态码分布、5xx 明细和按小时请求趋势。样例中的 500 与 502 各 5,000 次，合计 10,000 次。

## 截图

1. [初始化、分析输出与独立核对](01-初始化与统计核对.png)
2. [热门 URL、状态码、5xx 明细与小时趋势](02-报表明细.png)
