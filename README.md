# Ruby 3.4 开发镜像

本仓库构建基于 Debian 11 和 Debian 12 的多架构 Ruby 3.4 开发镜像。两个变体均包含 Node.js 22、OpenResty、s6-overlay、OpenSSH、cron 和常用命令行工具。

当前只维护 Debian 11 和 Debian 12，不计划引入其他 Debian 版本。

这些镜像主要面向开发环境和可信的内部环境。镜像默认以 root 身份运行、启动 SSH 服务并暴露 22 端口；用于生产环境前，请先评估这些默认行为是否合适。

## 支持的镜像变体

| 基础系统 | 架构 | JavaScript 包管理器 | 完整标签 | 友好标签 |
| --- | --- | --- | --- | --- |
| Debian 11 / Bullseye | amd64、arm64 | Yarn | `de11-no22-op-s631-ya` | `node22-bullseye` |
| Debian 12 / Bookworm | amd64、arm64 | pnpm | `de12-no22-op-pn-s631` | `node22-bookworm` |

镜像发布到当前仓库对应的 GitHub Container Registry 路径：

```text
ghcr.io/<所有者>/<仓库>:<标签>
```

每个变体还会生成不可变标签：

```text
<完整标签>-sha-<完整 Git commit>
```

标签中包含完整变体名称，可以防止 Debian 11 和 Debian 12 在同一个 commit 上构建时相互覆盖。完整标签和友好标签会随新版本发布而移动，Git commit 标签不会改变。

## Dockerfile 命名

Dockerfile 名称由小写能力标记组成，标记之间使用 `-` 分隔：

```text
Dockerfile.<标记>-<标记>-<标记>
```

当前标记含义：

- `de11`：Debian 11 / Bullseye；
- `de12`：Debian 12 / Bookworm；
- `no22`：Node.js 22；
- `op`：OpenResty；
- `pn`：pnpm；
- `s631`：s6-overlay 3.1.x；
- `ya`：Yarn。

Ruby 3.4 是本仓库的基准版本，因此没有写入 Dockerfile 名称。

## 本地构建

构建 Debian 11 镜像：

```bash
docker build \
  -f Dockerfile.de11-no22-op-s631-ya \
  -t ruby-node22:node22-bullseye .
```

构建 Debian 12 镜像：

```bash
docker build \
  -f Dockerfile.de12-no22-op-pn-s631 \
  -t ruby-node22:node22-bookworm .
```

Dockerfile 支持 `linux/amd64` 和 `linux/arm64`。使用 Docker Buildx 可以同时构建两个架构：

```bash
docker buildx build \
  --platform linux/amd64,linux/arm64 \
  -f Dockerfile.de12-no22-op-pn-s631 .
```

## 运行镜像

默认命令是 `/init`，s6-overlay 会启动 sshd、cron 和 OpenResty：

```bash
docker run --detach \
  --publish 2222:22 \
  --publish 8080:80 \
  ruby-node22:node22-bookworm
```

启动后可以通过 <http://localhost:8080> 访问 OpenResty。

如果在 `docker run` 后指定其他命令，该命令会替换 `/init`，因此不会启动由 s6 管理的服务。可以利用这个行为进入交互式 shell：

```bash
docker run --rm --interactive --tty \
  ruby-node22:node22-bookworm bash
```

## 内置工具

两个变体都包含 Ruby 3.4、Node.js 22、OpenResty、Git、curl、wget、vim、ripgrep（`rg`）、fd、jq、yq、entr、rsync 和常用网络诊断工具。

Debian 11 镜像提供 Yarn，Debian 12 镜像提供 pnpm。

## 自动构建与测试

GitHub Actions 会构建 amd64 和 arm64 镜像。发布前，工作流会先启动一个 amd64 容器，并执行 `tests/smoke.sh`，检查：

- Ruby 和 Node.js 主版本；
- Yarn 或 pnpm；
- OpenResty 配置；
- 常用命令行工具；
- sshd、cron 和 OpenResty 三个 s6 服务；
- OpenResty HTTP 响应。

smoke test 脚本只会临时复制到测试容器，不会进入最终发布的镜像。

构建触发条件：

- 相关文件提交到 `main`；
- 面向 `main` 的相关 Pull Request；
- 通过 `workflow_dispatch` 手动触发；
- 每月 1 日台北时间 10:00 自动触发。

Pull Request 只构建和测试，不推送镜像。其他触发方式会发布完整标签、友好标签和不可变 Git commit 标签。发布镜像同时包含 SBOM 和 provenance。漏洞扫描目前只报告高危和严重问题，不阻止发布。

工作流使用维护者发布的可读版本标签。官方稳定 Action 使用 major 标签，例如 `actions/checkout@v4` 和 `docker/build-push-action@v6`，因此会自动获得同一 major 内的兼容更新；Trivy 使用明确的发布版本标签。Dependabot 每月检查一次 GitHub Actions 更新，并通过 Pull Request 提议需要显式处理的版本升级。

## 更新外部工具

Dockerfile 固定了 yq 和 s6-overlay 的 SHA256。OpenResty、NodeSource 和 Yarn 使用的 APT 仓库公钥保存在 `keyrings/` 中，由 Git 版本控制，而不是在构建时从网络下载信任根。

当前纳入仓库的主密钥指纹：

- OpenResty：`E52218E7087897DC6DEA6D6D97DB7443D5EDEB74`；
- NodeSource：`6F71F525282841EEDAF851B42F59B5F99B1BE0B4`；
- Yarn：`72ECF46A56B4AD39C907BBB71646B01B86E50310`；
- Yarn 2026：`4EF8150F4F2D7DE44F1DFF0BB42879CC6B38E118`。

升级这些工具或仓库密钥时，需要同时更新：

- 两个 Dockerfile 中的版本号；
- amd64 和 arm64 对应的 SHA256；
- 发生主密钥轮换时，审核并替换 `keyrings/` 中对应的公钥，同时更新上面的指纹记录。

## 维护约束

不同包和功能区域必须保留独立的 `RUN`。OpenSSH、cron、OpenResty、Node.js、Yarn、pnpm、yq 和 s6-overlay 不应仅为了减少镜像层数而合并到一个安装块中。

不同功能块中重复执行 `apt-get update` 是有意设计。每个使用 APT 的功能块都应在同一个 `RUN` 内完成更新索引、安装、清理缓存和删除 `/var/lib/apt/lists/*`。

`s6-services/` 只应存放两个镜像可以完全共用的服务定义。如果 Debian 11 和 Debian 12 以后需要不同的服务脚本，应将 Dockerfile 和对应服务文件移动到各自的变体目录，避免一个变体的修改意外影响另一个变体。

本 README 是项目说明、构建方式和维护规则的唯一文档来源。相关内容发生变化时只更新本文件，不要在 `CLAUDE.md` 中复制一份。
