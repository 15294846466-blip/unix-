# 初始化与巡检验收记录

2026 年 12 月 9 日，在 Windows 11 + WSL2 的 Ubuntu 26.04.1 LTS（x86_64）、Docker 29.10.0 环境中，
基于小组仓库提交 `6042d5e` 的克隆，完成 `init.sh` 幂等验证、`check.sh` 告警验证、
`acceptance.sh` 全部 12 项自动检查、以及容器删除后的数据持久化验证。

## 1. init.sh 幂等

连续执行两次 `bash init.sh`，两次输出均为 `.env 已存在，跳过`，退出码均为 0，
前后 `.env` 的 SHA-256 完全一致，说明已有配置没有被覆盖、密码没有被重新生成。

| 次数 | 输出 | 退出码 | .env 变化 |
| --- | --- | --- | --- |
| 第 1 次 | `.env 已存在，跳过` | 0 | 不变 |
| 第 2 次 | `.env 已存在，跳过` | 0 | 不变 |

原理：`init.sh` 第 42 行用 `[[ -e "$ROOT/.env" || -L "$ROOT/.env" ]]` 判断，已存在即跳过；
随机密码只在“新生成”分支中用 `od -An -N24 -tx1 /dev/urandom` 产生；第 53 行再用
`set -o noclobber` 防止并发写覆盖。

## 2. check.sh 告警与恢复

| 场景 | 输出 | 退出码 |
| --- | --- | --- |
| 执行 `docker compose stop web` 后 | `ALERT: web state=exited unhealthy`<br>`ALERT: HTTP port 8080 is unavailable.` | **1** |
| 执行 `docker compose start web` 后 | `OK disk=1% memory=5% web=healthy port=8080` | **0** |

告警同时写入 `out/alert.log`，可看到同一时间戳的两条 ALERT 记录，符合“异常返回非 0 并留痕”的设计。

## 3. 验收 12 项自动检查（acceptance.sh）

执行 `bash scripts/acceptance.sh`，结果：

```
SUMMARY passed=12 failed=0
Evidence directory: out/acceptance-20261209-111809-14752
```

| # | 检查项 | 结果 |
| --- | --- | --- |
| 1 | repeat-initialization | PASS |
| 2 | configuration-unchanged | PASS |
| 3 | analysis-regression | PASS |
| 4 | generate-100000-sample | PASS |
| 5 | analyze-sample | PASS |
| 6 | independent-sample-counts | PASS |
| 7 | compose-config | PASS |
| 8 | live-inspection | PASS |
| 9 | nonroot-user | PASS |
| 10 | image-below-300MB | PASS |
| 11 | readonly-bind-mounts | PASS |
| 12 | published-csv | PASS |

逐项结论见同目录 `results.csv`（从 `out/acceptance-20261209-111809-14752/` 复制）。

> 说明：本机 Docker 原本需要 sudo，`acceptance.sh` 的 `sudo -n docker` 兜底在管道/子 shell 中不稳定，
> 报 `Docker unavailable`。将当前用户加入 docker 组并重新登录后，脚本走 `docker` 直连，
> 12 项一次通过。

## 4. 数据持久化（手工第 14 项）

验证方法：在宿主机 `out/` 放一个标记文件，删除容器后看文件是否还在，再重新部署确认。

| 阶段 | access.log | persist-test.txt | 容器 |
| --- | --- | --- | --- |
| `down` 之前 | 9906800 字节，Dec 7 16:59 | 24 字节，Dec 9 11:22 | Up (healthy) |
| `docker compose down` 之后 | **不变** | **不变**，内容仍为 `persist-test-1796786552` | 已删除（Container removed） |
| `bash deploy.sh` 之后 | 不变 | 不变 | Up (healthy)，`0.0.0.0:8080->8080/tcp` |

结论：数据保存在宿主机目录，而不是容器内。`compose.yml` 的三处绑定挂载为：

- `data/logs` → `/input-logs`（只读原始日志）
- `out` → `/reports`（只读展示）
- `conf` → `/etc/nginx/templates`（只读配置模板）

## 5. 验收 14 项对照

| 来源 | 项数 | 覆盖 |
| --- | --- | --- |
| `acceptance.sh` 自动 | 12 | 见上表 |
| 手工：停服告警 | 1 | 第 2 节 |
| 手工：删除容器后数据仍在 | 1 | 第 4 节 |

## 未完成项

- 未安装 cron 定时任务（`scripts/install-cron.sh` 未执行）
- Excel 导出、教师机器、答辩演练未验证

## 截图

- 01 幂等：init.sh 连续两次“已存在，跳过”，.env 哈希不变
- 02 验收 12 项：`passed=12 failed=0`
- 03 停服告警：停服 `exit=1` + ALERT，恢复 `exit=0`
- 04 数据持久化：`down` 前后文件不变、标记文件仍在
- 05 重新部署：`deploy.sh` 成功，容器 healthy，标记文件仍可读取
