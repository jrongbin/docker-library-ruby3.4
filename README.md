# Ruby 3.4 开发镜像

本仓库构建基于 Debian 12 的多架构 Ruby 3.4 开发镜像。镜像包含 Node.js 22、OpenResty、s6-overlay、OpenSSH、cron 和常用命令行工具。

当前只维护 Debian 12，不计划引入其他 Debian 版本。

这些镜像主要面向开发环境和可信的内部环境。镜像默认以 root 身份运行、启动 SSH 服务并暴露 22 端口；用于生产环境前，请先评估这些默认行为是否合适。

## 支持的镜像变体

| 基础系统 | 架构 | JavaScript 包管理器 | 完整标签 | 友好标签 |
| --- | --- | --- | --- | --- |
| Debian 12 / Bookworm | amd64、arm64 | pnpm | `de12-no22-op-pn-s631` | `node22-bookworm` |

镜像发布到当前仓库对应的 GitHub Container Registry 路径：

```text
ghcr.io/<所有者>/<仓库>:<标签>
```

每个变体还会生成用于追溯和回退的标签：

```text
<完整标签>-<UTC 构建日期，格式为 YYYYMMDD>
<完整标签>-sha-<完整 Git commit>
```

标签中包含完整变体名称，可以防止不同变体在同一个 commit 上构建时相互覆盖。完整标签和友好标签会随新版本发布而移动。日期标签保留当天最后一次发布的镜像，新版本有问题时，可以改用之前的日期标签，例如 `de12-no22-op-pn-s631-20270101`。代码没有更新时，重新构建会覆盖同一个 Git commit 标签，因此回退时使用日期标签。

## Dockerfile 命名

Dockerfile 名称由小写能力标记组成，标记之间使用 `-` 分隔：

```text
Dockerfile.<标记>-<标记>-<标记>
```

当前标记含义：

- `de12`：Debian 12 / Bookworm；
- `no22`：Node.js 22；
- `op`：OpenResty；
- `pn`：pnpm；
- `s631`：s6-overlay 3.1.x。

Ruby 3.4 是本仓库的基准版本，因此没有写入 Dockerfile 名称。

## 本地构建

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

默认命令是 `/init`，s6-overlay 会启动 sshd、cron 和 OpenResty。镜像不包含 SSH host key，sshd 要等项目提供 host key 后才能正常运行，做法见「配置 SSH host key」。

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

## 配置 SSH host key

host key 是服务器的身份凭证。如果把它打进公开镜像，所有容器会共用同一套私钥，任何能拉取镜像的人都可以冒充这些服务器。因此 Dockerfile 会删除安装 OpenSSH 时自动生成的 host key，镜像启动时也不会生成。`/etc/ssh/sshd_config` 等其他 SSH 配置保持不变。

使用 SSH 的项目需要自行提供 host key。没有 host key 时，sshd 会报错 `no hostkeys available` 并被 s6 反复重启，cron 和 OpenResty 不受影响。

项目可以在自己的镜像里加入启动脚本，由每个容器生成自己的 host key。先新建 `ssh_host_keys.sh`：

```sh
#!/bin/sh
ssh-keygen -A
```

再在项目的 Dockerfile 中把脚本放进 `/etc/cont-init.d/`：

```dockerfile
FROM ghcr.io/<所有者>/<仓库>:node22-bookworm
COPY --chmod=755 ssh_host_keys.sh /etc/cont-init.d/ssh_host_keys.sh
```

`ssh-keygen -A` 只补齐缺少的 host key，所以重启容器时指纹不变，重建容器后指纹会变化。需要在重建后保持指纹时，由项目保存 host key，并在运行时挂载到 `/etc/ssh/ssh_host_ed25519_key` 等默认路径。

不使用 SSH 的项目可以在自己的 Dockerfile 中停用 sshd：

```dockerfile
RUN rm /etc/s6-overlay/s6-rc.d/user/contents.d/sshd
```

## 内置工具

镜像包含 Ruby 3.4、Node.js 22、pnpm、OpenResty、Git、curl、wget、vim、ripgrep（`rg`）、fd、jq、yq、entr、rsync 和常用网络诊断工具。

## 自动构建与测试

GitHub Actions 会构建 amd64 和 arm64 镜像。发布前，工作流会先启动一个 amd64 容器，并执行 `tests/smoke.sh`，检查：

- Ruby 和 Node.js 主版本；
- pnpm；
- OpenResty 配置；
- 常用命令行工具；
- 镜像不包含 SSH host key；
- sshd、cron 和 OpenResty 三个 s6 服务；
- OpenResty HTTP 响应。

smoke test 脚本只会临时复制到测试容器，不会进入最终发布的镜像。

构建触发条件：

- 相关文件提交到 `main`；
- 面向 `main` 的相关 Pull Request；
- 通过 `workflow_dispatch` 手动触发；
- 每月 1 日台北时间 10:00 自动触发。

### 代码没有更新时重新发布镜像

每月的定时构建不依赖代码提交。需要立即更新时，在 GitHub Actions 页面打开 `Build Debian 12 Image`，点击「Run workflow」并选择 `main`，或者执行：

```bash
gh workflow run node22-bookworm.yml --ref main
```

CI 把构建日期作为 `APT_CACHE_DATE` 传给 Dockerfile，日期变化后所有 APT 层都会重新安装，不使用旧缓存。基础镜像有更新时，构建也会使用新的基础镜像。

公开仓库连续 60 天没有活动时，GitHub 会停用定时工作流。每次定时运行都会通过 `keep-schedule-enabled` job 重新启用当前工作流，避免每月构建中断。工作流已经被停用时，需要先在 GitHub Actions 页面手动启用。

### 变体之间的隔离

每个变体使用独立的入口工作流，例如 `node22-bookworm.yml`，构建步骤共用 `docker-build.yml`。各变体的运行记录、并发组、构建缓存和镜像标签互相独立，一个变体构建失败时，其他变体照常构建和发布。新增变体时，新建一个入口工作流，并使用不同的工作流名称、`tag` 和 `alias`；不要把多个变体放进同一个工作流。

构建或 smoke test 失败时不会推送，线上标签继续指向上一次成功发布的镜像。

### 发布内容

Pull Request 只构建和测试，不推送镜像。其他触发方式会发布完整标签、友好标签、日期标签和 Git commit 标签。发布镜像同时包含 SBOM 和 provenance。漏洞扫描目前只报告高危和严重问题，不阻止发布。

工作流使用维护者发布的可读版本标签。官方稳定 Action 使用 major 标签，例如 `actions/checkout@v4` 和 `docker/build-push-action@v6`，因此会自动获得同一 major 内的兼容更新；Trivy 使用明确的发布版本标签。Dependabot 每月检查一次 GitHub Actions 更新，并通过 Pull Request 提议需要显式处理的版本升级。

## 更新外部工具

Dockerfile 固定了 yq 和 s6-overlay 的 SHA256。OpenResty 和 NodeSource 使用的 APT 仓库公钥保存在 `keyrings/` 中，由 Git 版本控制，而不是在构建时从网络下载信任根。

当前纳入仓库的主密钥指纹：

- OpenResty：`E52218E7087897DC6DEA6D6D97DB7443D5EDEB74`；
- NodeSource：`6F71F525282841EEDAF851B42F59B5F99B1BE0B4`。

升级这些工具或仓库密钥时，需要同时更新：

- Dockerfile 中的版本号；
- amd64 和 arm64 对应的 SHA256；
- 发生主密钥轮换时，审核并替换 `keyrings/` 中对应的公钥，同时更新上面的指纹记录。

## 维护约束

不同包和功能区域必须保留独立的 `RUN`。OpenSSH、cron、OpenResty、Node.js、pnpm、yq 和 s6-overlay 不应仅为了减少镜像层数而合并到一个安装块中。

不同功能块中重复执行 `apt-get update` 是有意设计。每个使用 APT 的功能块都应在同一个 `RUN` 内完成更新索引、安装、清理缓存和删除 `/var/lib/apt/lists/*`。

`s6-services/` 只应存放所有变体可以完全共用的服务定义。如果以后新增的变体需要不同的服务脚本，应将 Dockerfile 和对应服务文件移动到各自的变体目录，避免一个变体的修改意外影响另一个变体。

本 README 是项目说明、构建方式和维护规则的唯一文档来源。相关内容发生变化时只更新本文件，不要在 `CLAUDE.md` 中复制一份。
