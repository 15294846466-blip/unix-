#成员3：数据与分析验证
##一、复算结果对照
| 指标 | analyze.sh 报告值 | 手工复算值 | 误差 |
|---|---|---|---|
| 总请求数 | 100000 | 100000 | 0 |
| 独立 IP 数 | 1000 | 1000 | 0 |
| TOP10 URL 请求数 | 每项 10000 | 每项 10000 | 0 |
| 5xx 总数 | 10000 | 10000 | 0 |
| 5xx 明细 | 500 / x5000；502 /courses x5000 | 完全一致 | 0 |

##二、手工复算命令
```bash
wc -l < data/logs/access.log
awk '{print $1}' data/logs/access.log | sort -u | wc -l
awk '{print $7}' data/logs/access.log | sort | uniq -c | sort -rn | head -10
awk '$9>=500 && $9<=599' data/logs/access.log | wc -l
awk '$9>=500 && $9<=599 {print $9, $7}' data/logs/access.log | sort | uniq -c

##三、analyze.sh中各指标的统计实现
脚本采用awk单遍扫描（BEGIN/END 结构），与上述管道式命令构成两套独立算法互验。
| 指标 | 实现代码 | 说明 |
|---|---|---|
| 总请求数 | total++ | 每成功解析一行 +1 |
| 独立 IP 数 | ips[p[1]]=1 到 for (ip in ips) unique++ | 关联数组天然去重 |
| TOP10 URL | urls[r[2]]++ 到 sort -k1,1nr 到 awk NR<=n | 计数后排序取前 N |
| 状态码分布 | statuses[s[1]]++ | 按状态码计数 |
| 5xx 总数 | if (s[1] ~ /^5/) five++ | 正则匹配 5 开头 |
| 5xx 明细 | errors[s[1] TAB r[2]]++ | 状态码加 URL 组合计数 |
| 按小时趋势 | hour=sprintf(...) 后 hours[hour]++ | 解析时间戳为小时键 |
###数据质量保障
-空行忽略：/^[[:space:]]*$/ { next }
-格式校验：校验IP、时区偏移、HTTP版本、状态码、字节数及日期各字段合法区间，
任一行不合法则bad++，最终if (bad) exit 1，不产出报表
-原子写入：mktemp -d生成临时目录，trap保证清理，成功后mv覆盖，
中途失败不破坏旧报表

##四、.gz压缩包支持改造点
核心改动仅一处，即脚本末尾的输入重定向。
原写法：} < "$LOG"
改为：用进程替换把文件换成解压流
} < <(case "$LOG" in *.gz) zcat -- "$LOG" ;; *) cat -- "$LOG" ;; esac)
配套改动两处：
1. 依赖检查 for c in awk sort mktemp mv date chmod 追加 zcat
2. usage 说明中「未压缩访问日志」改为「支持未压缩及 .gz 压缩日志」
原理：全部统计逻辑作用于awk的标准输入流，把文件换成解压流后，下游计数逻辑无需任何修改。
