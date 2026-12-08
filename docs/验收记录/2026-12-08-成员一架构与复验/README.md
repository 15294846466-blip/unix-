# 成员一架构整理与复验进度

2026 年 12 月 8 日，基于主分支 6042d5e 整理成员一架构材料，并进行本地分析复验。文档整理与本轮自动操作由 Codex 工具辅助完成，成员一须亲自理解并确认答辩内容。

## 已完成

架构与设计取舍、跨平台差异和执行总纲修正说明已存放在 docs/成员一。补充 YAML 的 LF 换行规则。git check-attr 确认 init.sh 与 compose.yml 使用 LF，run-windows.cmd 使用 CRLF。

本机 macOS 执行 bash scripts/acceptance.sh --local，6 项检查全部通过，内部包含 8 组分析回归。结果包括重复初始化、配置保留、分析回归、生成合成日志、分析样例与七项样例指标核对。记录见 macos-checks.log 和 macos-results.csv。

## Ubuntu 本轮结果

在 Mac 的 UTM 中正常关闭并启动 Ubuntu 后，于 Ubuntu 22.04.5 LTS arm64、Docker 24.0.9、Compose 2.24.7 环境复验原有 /home/clancy/logops 实例。17 个运行脚本与配置文件的 SHA-256 均与当前仓库运行代码一致，清单和核对结果保存在 ubuntu/code.sha256 与 ubuntu/code-match.log。记录采用 UTC，换算北京时间加 8 小时，NTP 已同步。

| 检查 | 结果与证据 |
| --- | --- |
| deploy.sh 再次部署 | 成功，见 ubuntu/deploy.log |
| 部署耗时 | 11 秒，已有 Docker、基础镜像及构建缓存，见 ubuntu/timing.log |
| check.sh | 退出成功，磁盘 63%、内存 10%、web healthy，见 ubuntu/check.log |
| 完整验收 | 12 项通过、0 项失败，含 8 组分析回归 |
| 容器运行用户 | nginx，见 ubuntu/user.log |
| 镜像大小 | 61,437,992 字节，见 ubuntu/acceptance/checks.log |
| 三个绑定挂载 | 原始日志、报告、配置均为只读，见 ubuntu/acceptance/checks.log |
| /healthz 与发布 CSV | HTTP 请求成功，健康接口返回 ok |
| Mac 浏览器看板 | Safari 实际加载看板，显示 100000、1000、10000，截图另附 |

11 秒为已有环境中原实例的再次部署计时。新电脑安装环境、Windows/amd64、教师电脑复现、其他成员独立运行以及全组排练仍需实际执行。本轮未再次执行停止告警、持久化故障注入或失败回滚，前期记录按原日期保留。

本轮文档整理、部署与自动复验由工具辅助完成。成员一需要亲自阅读材料并理解实际操作后用于答辩。

## 实际窗口截图

[Ubuntu 部署与完整验收](Ubuntu部署与12项验收.png)

[Mac Safari 实际访问 Ubuntu 看板](Mac浏览器实际访问Ubuntu看板.png)
