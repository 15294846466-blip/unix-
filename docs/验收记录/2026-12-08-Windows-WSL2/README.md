# Windows 11 + WSL2 全链路复现记录

- 日期：2026-12-08
- 机器：LAPTOP-5AGVBQGQ / Windows 11 + WSL2 Ubuntu
- 工具链：git 2.53.0、Docker 29.10.0、Docker Compose v5.8.0
- 被测提交：`6042d5e`（main，经镜像浅克隆 `--depth 1` 取得）
- 说明：本文为他人代码在本机的独立复现，未修改被测代码。

## 一、初始化幂等（验收 2）

| 步骤 | 命令 | 结果 |
| --- | --- | --- |
| 首次 | `bash ./init.sh` | `.env` 已生成（含随机密码，权限 600） |
| 二次 | `bash ./init.sh` | `.env 已存在，跳过`，退出码 0 |
| 一致性 | `sha256sum .env` 两次比对 | 均为 `84d2d2af9fe32f50afb79bd9a8653aa80c0b48660aeec8ac941df93cef2878fd` |

## 二、分析口径核对（验收 5）

| 指标 | analyze.sh | 独立复算命令 | 复算结果 |
| --- | ---: | --- | ---: |
| 总请求 | 100000 | `wc -l < data/logs/access.log` | 100000 |
| 独立 IP | 1000 | `awk '{print $1}' data/logs/access.log \| sort -u \| wc -l` | 1000 |
| 5xx | 10000 | `awk '$9 ~ /^5[0-9][0-9]$/' data/logs/access.log \| wc -l` | 10000 |

`out/summary.csv` 中 `total_requests=100000`、`unique_ips=1000`、`5xx_total=10000`，与手工结果误差为 0。

## 三、参数校验（验收 4）

| 命令 | 结果 |
| --- | --- |
| `bash ./analyze.sh` | 提示「参数错误：必须指定 --log」并打印用法，退出码 2 |
| `bash ./analyze.sh --help` | 打印用法，退出码 0 |

## 四、容器与健康（验收 7、8、9）

- `docker compose ps` → `Up (healthy)`，端口 `0.0.0.0:8080->8080/tcp`
- `curl -f http://127.0.0.1:8080/healthz` → 200，返回 `ok`
- `docker compose exec -T web whoami` → `nginx`（非 root）
- 三条只读绑定：`data/logs→/input-logs`、`out→/reports`、`conf→/etc/nginx/templates`
- 浏览器访问 `http://localhost:8080/` 正常渲染六类指标

## 五、故障注入（验收 11）

| 操作 | check.sh 结果 |
| --- | --- |
| 服务正常 | `OK disk=1% memory=5% web=healthy port=8080`，rc=0 |
| `docker compose stop web` | `ALERT: web state=exited unhealthy`、`ALERT: HTTP port 8080 is unavailable.`，rc=1 |

告警同时写入 `out/alert.log`。

## 六、数据持久化（验收 10）

`docker compose down`（不带 `-v`）后再 `up -d`，容器恢复 healthy，宿主目录内容不变：`data/logs/access.log` 9906800 字节、`out/report.md` 1525 字节、`out/summary.csv` 1264 字节。容器内 `ls /reports` 可见 `report.md`、`summary.csv`、`alert.log`。

## 七、结论与未覆盖项

- 结论：在 Windows 11 + WSL2 Ubuntu 环境下，`6042d5e` 可从零跑通初始化、分析、部署、巡检、持久化全流程，指标与作者口径一致。
- 未覆盖：Windows 原生 `run-windows.ps1` 入口、断网重建、cron 真实触发、Excel 打开 CSV 的兼容性。

## 八、截图

1. [初始化幂等](01-初始化幂等.png)
2. [指标核对](02-指标核对.png)
3. [容器 healthy 与挂载](03-容器healthy.png)
4. [告警与恢复](04-告警与恢复.png)
5. [网页看板](05-网页看板.png)
