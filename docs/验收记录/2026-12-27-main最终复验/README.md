# 2026-12-27 main 最终复验

- 日期：2026-12-27
- 分支/提交：main @ 22f146c
- 环境：Windows 11 + WSL2 Ubuntu 26.04.1 LTS (x86_64)，Docker 29.10.0
- 说明：被测代码自 2026-12-10 后未修改；12/24–12/27 合并的 PR #2/#3/#6/#7 仅涉及文档、README 与 .gitattributes。

## 命令与结果

| 步骤 | 命令 | 结果 |
| --- | --- | --- |
| 部署 | `bash deploy.sh` | 成功，容器 `logops-web-1` healthy，端口 8080 |
| 回归 | `bash scripts/verify.sh` | 8 组自检全部 PASS |
| 自动验收 | `bash scripts/acceptance.sh` | `SUMMARY passed=12 failed=0`，证据目录 `out/acceptance-20261227-165942-2102` |
| 停服告警 | `docker compose stop web && bash check.sh` | `ALERT: web state=exited unhealthy`、`ALERT: HTTP port 8080 is unavailable.`，`exit=1` |
| 恢复巡检 | `docker compose start web && sleep 15 && bash check.sh` | `OK disk=1% memory=5% web=healthy port=8080`，`exit=0` |

## 证据

- `01-verify与acceptance全通过.png`：verify 8 组 + acceptance 12 项 PASS + 容器 healthy
- `02-停服告警与恢复.png`：停服 exit=1、恢复 exit=0
- `results.csv`、`checks.log`：复制自 `out/acceptance-20261227-165942-2102`

## 结论

最新 main 在 Windows 11 + WSL2 环境下完整运行，部署、回归、12 项验收、故障告警与恢复全部通过。
