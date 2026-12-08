# 成员一架构整理与复验进度

2026 年 12 月 8 日，基于主分支 6042d5e 整理成员一架构材料，并进行本地分析复验。文档整理与本轮自动操作由 Codex 工具辅助完成，成员一须亲自理解并确认答辩内容。

## 已完成

架构与设计取舍、跨平台差异和执行总纲修正说明已存放在 docs/成员一。补充 YAML 的 LF 换行规则。git check-attr 确认 init.sh 与 compose.yml 使用 LF，run-windows.cmd 使用 CRLF。

本机 macOS 执行 bash scripts/acceptance.sh --local，6 项检查全部通过，内部包含 8 组分析回归。结果包括重复初始化、配置保留、分析回归、生成合成日志、分析样例与七项样例指标核对。记录见 macos-checks.log 和 macos-results.csv。

## Ubuntu 本轮状态

UTM 虚拟机已正常关机并重新启动，Ubuntu 22.04.5 LTS arm64 已进入用户会话。控制台日期为 2026-12-08。部署尚在等待 sudo 管理员验证，本轮 deploy.sh、check.sh 与容器 healthy 结果尚未取得，网页和部署截图待补。

前期 Ubuntu 运行记录按原日期保留，不能替代本轮复验结果。Windows 10/11、amd64、教师指定电脑以及全组排练仍由实际操作者补充证据。
