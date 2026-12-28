# 一键部署

## 安装

需要一台 Linux 服务器，内存至少 2 GB，x86_64 或 aarch64 架构。用 root 运行：

```bash
curl -fsSL https://github.com/acloudpeng/pterodactyl-panel-pro/releases/latest/download/install.sh -o install.sh && bash install.sh
```

国内服务器连不上 GitHub 时，用 Gitee 下载：

```bash
curl -fsSL https://gitee.com/hbnjp/pterodactyl-panel-pro/raw/master/install.sh -o install.sh && bash install.sh
```

脚本会装好 Docker、面板、数据库和 Wings，并把这台机器登记成第一个节点，装完就能开服。国内服务器自动使用国内镜像。

在 Debian 12、Ubuntu 24.04 和 Rocky Linux 9 上测试过。CentOS、AlmaLinux、龙蜥、OpenCloudOS、openEuler 等使用相同的安装方式，但还没有逐个测试。

## 三种访问方式

| 方式 | 适合 | 需要放行的端口 |
|---|---|---|
| IP 或域名，不加密 | 试用、没有备案的服务器 | 80（可以改） |
| 域名，自动申请证书 | 直接对外使用 | 80、443 |
| 由宝塔、1Panel 或 nginx 转发 | 服务器上已经有网站 | 由您的 nginx 决定 |

还要放行 2022（SFTP）和游戏端口（默认 25565-25600，TCP 和 UDP）。节点和面板共用一个网址，不需要再开放 8080，也不用给节点单独申请证书。

不想逐项回答时，可以直接写参数：

```bash
bash install.sh --yes --url http://1.2.3.4
bash install.sh --yes --url https://panel.example.com --email me@example.com
bash install.sh --yes --url https://panel.example.com --proxy --port 8800
```

## 加入更多机器

在面板后台新建节点，在“配置”页生成自动部署命令，再到新机器上运行：

```bash
bash install.sh node --panel-url 面板网址 --token 令牌 --node 节点编号
```

这台机器只会安装 Docker 和 Wings，需要放行 8080、2022 和游戏端口。面板使用 https 时，这个节点也要有域名和证书。

## 日常维护

| 命令 | 作用 |
|---|---|
| `install.sh update` | 先备份，再更新面板、Wings 和这个脚本。游戏服务器不会停 |
| `install.sh backup` | 备份面板数据到 `/opt/pterodactyl-pro/backups` |
| `install.sh restore 目录` | 从备份恢复，也可以恢复到新装的机器上 |
| `install.sh password` | 重设用户密码 |
| `install.sh billing` | 启用 WHMCS 等计费系统的对接扩展 |
| `install.sh logs` | 查看日志 |
| `install.sh uninstall` | 卸载，数据会保留 |

备份不包含游戏服务器的文件，它们在 `/var/lib/pterodactyl/volumes`。

面板的设置在 `/opt/pterodactyl-pro/.env`，修改后运行 `install.sh restart` 生效。

## 发布新版本

先在 `CHANGELOG.md` 写好这个版本的说明。推送 `v` 开头的标签后，`.github/workflows/release.yml` 会构建两种架构的镜像，推送到 GHCR，并发布填好镜像地址的 `install.sh`。

发布成功后，`.github/workflows/gitee.yml` 会把 `install.sh` 同步到 Gitee，也可以在 Actions 页面手动运行。自己发布时，在仓库设置里添加变量 `GITEE_REPO`（用户名/仓库名）和密钥 `GITEE_TOKEN`（Gitee 私人令牌），不添加就跳过。
