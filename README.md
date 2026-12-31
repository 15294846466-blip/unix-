# logops Shell 与 Docker 日志分析服务

本项目将访问日志分析、报表展示、容器部署和巡检串成一个可重复执行的流程。运行时只使用 Bash、常见 Linux 工具、Docker 与 Compose；网页不依赖在线脚本或服务。

## 下载后启动

完整解压到自己可写、允许执行文件的目录，保留隐藏文件 `.env.example`。在老师指定的 Ubuntu 服务器终端进入包含 `start.sh` 的目录，确认本组获准部署后运行

```bash
bash start.sh
```

该命令恢复本项目入口脚本的属主执行权限，调用 `deploy.sh` 完成初始化、部署和分析，再执行 `check.sh`。同目录再次运行会重新部署本组服务。默认端口 8080，浏览器用老师公布的地址。脚本不安装软件、不修改用户组或 sudo 策略，也不会自动写入定时任务。

| 使用场景 | 命令 | 行为 |
| --- | --- | --- |
| 上台前只检查 | `bash start.sh --check` | 检查依赖、当前 Docker 访问、同名容器和端口；不创建配置或启动服务 |
| 按六步演示 | `bash start.sh --prepare` | 恢复执行位并预检，必要时在终端请求已有的 sudo 授权。接着按要求手动初始化两次、分析、部署、巡检和验挂载 |
| 仅本地分析 | `bash start.sh --local` | macOS 或 Linux 可用，无需 Docker，生成 out/report.md 与 out/summary.csv |
| 另行启用定时任务 | `bash start.sh --cron` | 须获管理员同意，并使用可直接访问 Docker 的账号。详见下文 |

要展示 Git 历史，请从仓库 clone。GitHub 的下载 ZIP 不含 .git。完整部署需要已有 Bash、Linux 常用工具、curl、Docker Engine 和 Compose v2，以及可用的构建缓存或可拉取基础镜像的网络。若提示权限不足、同名项目或端口冲突，请先由老师核实。禁止用共享管理员密码或更改套接字权限来解决。

## GitHub 仓库与小组协作

仓库地址：https://github.com/15294846466-blip/unix-

首次获取源码：

```bash
git clone https://github.com/15294846466-blip/unix-.git logops
cd logops
```

进入目录后运行 `bash start.sh`，或按下方三条命令分步运行。Git 不包含 `.env`、原始日志和运行报表；默认样例不存在时，部署脚本会生成合成测试数据。
仅分析可执行 `bash run.sh`。组员分支、提交、复验和合并步骤见 [小组协作说明](docs/小组协作说明.md)。
仓库上传保留已有真实的工具辅助提交；每位成员的贡献应来自本人后续实际完成并验证的工作。

成员一的准备材料见 [架构与设计取舍](docs/成员一/架构与设计取舍.md)、[跨平台差异与验证状态](docs/成员一/跨平台差异与验证状态.md) 和 [执行总纲修正说明](docs/成员一/执行总纲修正说明.md)。

## 环境与启动

完整部署环境为 Ubuntu 22.04、Docker 24、Compose v2。Windows 10/11 使用 WSL 2 的 Ubuntu，或在 Linux 虚拟机中运行；macOS 可以运行本地分析，完整 Linux 巡检请在虚拟机中运行。安装 Docker 的官方说明：https://docs.docker.com/engine/install/ubuntu/ 。首次构建需要预先准备 nginx:1.28-alpine 基础镜像；断网答辩前提前构建镜像。项目同时兼容该基础镜像提供的 arm64 与 amd64 平台，Windows 11 + WSL2 的历史复验见 docs/验收记录，新入口尚未在 Windows 上复测。

在本目录运行：

```bash
bash ./init.sh
bash ./deploy.sh
bash ./check.sh
```

交互部署优先使用当前账号。只有老师允许且账号已获 sudo 权限时，才在终端完成系统提示的验证。无权限请按 Ctrl+C，联系管理员。本项目不自动将用户加入 docker 组。Docker 未安装时，`init.sh` 明确报错；仅做分析可运行 `bash init.sh --local` 与 `bash run.sh`。

默认访问地址为 `http://服务器IP:8080/`，实际端口读取 `.env` 中的 WEB_PORT。可下载 `/reports/report.md` 和 `/reports/summary.csv`，健康检查为 `/healthz`。页面直接读取 CSV 展示六类统计结果。

Windows 环境准备参见 START-HERE.txt。已有 WSL 与 Docker 后，可执行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\run-windows.ps1 -Action Deploy
```

也可双击 `deploy-windows.cmd`。默认 WSL 发行版为 Ubuntu-22.04，可用 `-Distro` 改名。`run-windows.cmd` 保留为本地分析入口。

## 脚本与配置

| 文件 | 用途 |
| --- | --- |
| init.sh | 检查依赖、创建目录、生成随机密码，已有 .env 不覆盖 |
| analyze.sh | 接收 --log、--top、--out，生成 Markdown 与 CSV |
| deploy.sh | 构建镜像、启动、等待 healthy、生成报表；失败回滚 |
| check.sh | 检查磁盘、内存、容器状态、健康状态和 HTTP 端口；告警返回 1 并写 alert.log |
| scripts/report.sh | 每日生成默认日志报表 |
| scripts/install-cron.sh | 幂等安装当前用户的巡检与每日报表任务 |
| scripts/verify.sh | 八组分析与参数回归测试 |
| Dockerfile / compose.yml | 非 root Nginx、绑定挂载、网络、健康检查与日志限制 |

所有可执行脚本提供 --help。参数错误返回 2，运行失败返回 1，成功返回 0。`deploy.sh --log FILE` 可以指定输入，默认 data/logs/access.log；默认输入不存在时生成 10 万行样例。analyze.sh 的 --log 是必填参数。

.env.example 是模板，密码和端口不写入脚本或镜像。APP_PASSWORD 当前为预留配置，本版不启用数据库或登录认证，不应误认为网页存在密码保护。WEB_PORT 必须为 1024—65535，容器监听端口与宿主端口都来自该值。已有 .env 缺失的新配置使用非端口默认值，不修改原文件。

## 设计选择

Shell 在宿主机完成分析和巡检，容器只展示结果；没有为可选数据库引入额外服务，因此无需 depends_on。Nginx 以 nginx 用户运行，PID 和临时文件放在 /tmp；容器丢弃 capabilities，并启用 no-new-privileges。

挂载关系为：data/logs → /input-logs（只读原始日志）；out → /reports（只读展示）；conf → /etc/nginx/templates（只读配置模板）。页面写在镜像内，密码文件不会进入构建上下文。容器运行日志写入标准输出，Docker 按 10MB × 3 文件限制大小；原始日志和报表保留在宿主目录，删容器不丢数据。不要使用 down -v 删除其他项目的数据卷。

Dockerfile 的 WEB_PORT 构建参数必须从 .env 传入，建议始终用 Compose 构建。仅运行 docker build 时需要显式传入 `--build-arg WEB_PORT=...`。

部署失败时：首次部署撤销本次容器和网络；已有服务恢复旧镜像和原有运行状态，并还原报告；有上次成功配置时也恢复 Nginx 模板。失败信息保存在 out/deploy.log。部署锁位于 out/.deploy.lock，意外断电遗留锁时，先确认没有部署进程再移除空锁目录。项目不会执行 Docker 系统清理或删除原始日志。

## 定时任务

共享服务器先征求管理员同意。默认启动不写入 cron。确需定时任务时，请在部署成功后使用已有 Docker 访问权限的账号执行

```bash
bash start.sh --cron
crontab -l
```

每 5 分钟巡检一次，每天服务器本地时间 01:00 生成报告。使用绝对路径和明确的 PATH。重复运行只更新当前目录对应的 LOGOPS 区块。读表出错、其他目录已有同名任务、未检测到 cron 进程或精简环境无法直接访问 Docker 时会停止。终端临时 sudo 验证不会自动传给定时任务。不要让 root 定时执行学生可修改的脚本。

回读任务表只能确认已写入。等到触发时间后，分别核对 `out/cron-check.log`、`out/cron-report.log` 和异常记录 `out/alert.log` 的时间与内容。

## 分析口径

支持未压缩的 nginx/Apache common、combined 日志。六类统计是总请求、独立 IP、TOP N URL、状态码分布、5xx 明细与日期小时趋势。URL 包含查询串；IP 按首字段字符串去重；小时采用日志本地时间，不进行时区转换。空行忽略；格式错误时拒绝本次分析并保留旧报表；空文件产生零值报告。不支持 .gz、JSON 或自定义字段格式，分析前建议复制稳定日志。

CSV 使用 UTF-8 BOM 与 CRLF，便于 Excel 识别。网页读取 CSV 时使用文本节点展示 URL。

## 测试和现场演示

```bash
bash ./scripts/verify.sh
sudo docker compose config --quiet
sudo docker compose ps
sudo docker compose exec -T web whoami
curl -f http://127.0.0.1:8080/healthz
```

以上 curl 的端口需与你的 .env 一致。合成样例预期：总请求 100000、独立 IP 1000；200 为 85000；404、500、502 各 5000；5xx 合计 10000。手工核对可使用 wc -l、首字段去重以及 grep 状态码。

停容器演练：执行 `sudo docker compose stop web`，再运行 check.sh，应该返回 1 并留下告警；之后执行 `sudo docker compose start web`，等待 healthy 再巡检。要区分主动 stop 与进程异常退出：unless-stopped 不会替你启动主动停止的容器。

回滚演练：已有健康服务时，将格式错误的测试日志传给 `deploy.sh --log`；分析失败后，应返回 1，旧服务恢复健康，原有报表不变。测试完确认网页可访问。

正式答辩需保留真实 Git 协作记录、截图和分工表，当前包不虚构历史或组员贡献。

## 分工表

成员已确认，学号和职责由各位据实补充。

| 姓名 | 班级 | 学号 | 角色与模块 | 实际贡献及提交 |
| --- | --- | --- | --- | --- |
| 周浴 | 统计2401 | 202421090433 | 数据与分析验证 | 编写并验证日志统计脚本+演示 |
| 李雅琦 | 统计2401 | 202421090097 | 容器与编排验证（M3、M4） | Windows 11 + WSL2 全链路复验（初始化幂等 |
| 李慧琪 | 统计2401 | 202421090450 | 初始化与巡检 + 测试与文档 | docs/验收记录/2026-12-09-初始化与巡检/ |
| 郑棋阳 | 信管2402 | 202421130332 | 架构、部署与文档 | 验证日志分析（[PR #1](https://github.com/15294846466-blip/unix-/pull/1)）和 Ubuntu 部署（[PR #2](https://github.com/15294846466-blip/unix-/pull/2)），完善报告。 |

## 可重复验收记录

仅分析验收：`bash scripts/acceptance.sh --local`。
已部署的 Ubuntu 完整检查：请使用能访问 Docker 的终端运行 `bash scripts/acceptance.sh`。
输出位于 out/acceptance-日期-进程号，含 checks.log、results.csv、sample-report。
可用 --out DIR 指定新目录；已有验收目录不覆盖；--help 查看边界。
脚本不停止或重建服务；故障注入、重启持久化、失败回滚、cron 真正执行、Excel 和团队答辩仍需各自记录。

## 严格文件权限环境

完整初始化会将两个公开 Nginx 配置文件设为 0644、conf 与 out 目录设为 0755；生成的 Markdown/CSV 报告明确设为 0644，避免 umask 077 导致非 root 容器无法读取。仅分析初始化不调整 conf/out 目录权限。.env 保持 0600，原始日志的权限不会因此扩大。新增回归覆盖严格 umask 下的报表权限。
