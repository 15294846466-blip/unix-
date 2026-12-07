# Windows 11 + WSL2 环境复现与部署验收记录

2026 年 12 月 7 日，在 Windows 11 的 WSL2 中（Ubuntu 26.04.1 LTS，x86_64），从小组 GitHub 仓库
克隆源码（提交 6042d5e），完成初始化、10 万行合成日志分析、独立核对、回归自检与容器部署验证。

## 环境

- Windows 11 + WSL2
- Ubuntu 26.04.1 LTS（codename resolute），x86_64。项目 README 要求的完整环境为 22.04，
  本次在 26.04 上验证通过，可作为版本兼容性参考
- Docker 29.10.0（build fdd4b8e）

## 步骤与结果

| # | 命令 | 实际结果 |
| --- | --- | --- |
| 1 | `git log --oneline -1` | 6042d5e，与 origin/main 一致 |
| 2 | `lsb_release -a; uname -m; docker --version` | Ubuntu 26.04.1 LTS / x86_64 / Docker 29.10.0 |
| 3 | `bash scripts/verify.sh` | 全部 8 组自检通过 |
| 4 | `bash init.sh --local` | .env 已生成，权限 600（-rw-------） |
| 5 | `bash scripts/generate-sample.sh --lines 100000` | 生成 100000 行合成日志 |
| 6 | `bash analyze.sh --log data/logs/access.log --top 10 --out out` | 请求 100000、独立 IP 1000、5xx 10000；生成 report.md 与 summary.csv |
| 7 | `sudo bash check.sh` | OK disk=1% memory=5% web=healthy port=8080 |
| 8 | `curl -f http://127.0.0.1:8080/healthz` | 200 OK |
| 9 | 浏览器访问 http://localhost:8080/ | 报表正常加载，显示总请求 100000、独立 IP 1000、5xx 10000 与 TOP 10 URL |

## 独立核对

| 指标 | 脚本输出 | 独立命令核对 | 是否一致 |
| --- | ---: | --- | --- |
| 总请求数 | 100000 | `wc -l < data/logs/access.log` → 100000 | 一致 |
| 独立 IP 数 | 1000 | `awk '{print $1}' … \| sort -u \| wc -l` → 1000 | 一致 |
| 200 响应数 | 85000 | `awk '$9 == 200'` → 85000 | 一致 |
| 5xx 响应数 | 10000 | `awk '$9 ~ /^5[0-9][0-9]$/'` → 10000 | 一致 |

四项指标与 README 声明的合成样例预期完全一致，说明 analyze.sh 的解析与统计口径正确。

## 遇到的问题与处理

首次执行 `bash deploy.sh` 报 `ERROR: Docker unavailable or permission denied`，`check.sh` 同样告警。
Docker CLI 版本可正常输出，说明问题在于当前用户不在 docker 组、且脚本的 `sudo -n docker` 兜底未获授权。
执行 `sudo -v` 授权后重新检查，`check.sh` 返回 `OK disk=1% memory=5% web=healthy port=8080`，
`curl /healthz` 返回 200，网页报表可正常访问。

## 未完成项

- 未安装 cron 定时巡检（`scripts/install-cron.sh` 未执行）
- 教师机器与答辩排练未验证
- arm64 平台未验证

## 截图

- 01 环境与版本（Ubuntu 26.04.1 / x86_64 / Docker 29.10.0）
- 02 回归自检 8 组通过
- 03 初始化生成 .env
- 04 生成样例与分析输出
- 05 独立核对四个数字
- 06 报表预览
- 07 巡检结果（web=healthy port=8080）
- 08 网页访问报表
- 09 首次部署的 Docker 权限报错
