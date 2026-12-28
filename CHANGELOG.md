# 更新记录

## v0.1.4

改进安装脚本，面板功能没有变化。

- 下载镜像中断时自动重试，不用再手动重新运行
- 域名解析慢时不再跳过国内镜像站，换来源时会提示
- `update` 会同时更新安装脚本自己
- 发布新版本时先让国内镜像站缓存好，减少刚发布时下载超时

**升级**（会先自动备份，游戏服务器不停）。v0.1.3 和更早的版本这次需要重新下载安装脚本：

```bash
curl -fsSL https://github.com/acloudpeng/pterodactyl-panel-pro/releases/latest/download/install.sh -o install.sh && bash install.sh update
```

连不上 GitHub 时，用 Gitee 下载：

```bash
curl -fsSL https://gitee.com/hbnjp/pterodactyl-panel-pro/raw/master/install.sh -o install.sh && bash install.sh update
```

两边都连不上，可以先更新面板，再从面板镜像里取出新脚本：

```bash
bash /opt/pterodactyl-pro/install.sh update
docker run --rm --entrypoint cat ghcr.io/acloudpeng/pterodactyl-panel-pro:latest /app/addons/install.sh > install.sh && bash install.sh update
```

以后更新只需要运行：

```bash
bash /opt/pterodactyl-pro/install.sh update
```

**全新安装**：

```bash
curl -fsSL https://github.com/acloudpeng/pterodactyl-panel-pro/releases/latest/download/install.sh -o install.sh && bash install.sh
```

连不上 GitHub 时，用 Gitee 下载：

```bash
curl -fsSL https://gitee.com/hbnjp/pterodactyl-panel-pro/raw/master/install.sh -o install.sh && bash install.sh
```

## v0.1.3

更新构建工具，面板功能没有变化。已经在用 v0.1.2 的可以不急着升级。

- 更新 10 个有安全公告的开发工具，包括 vite、vitest、eslint、cross-spawn 和 shell-quote。它们只在开发和构建时使用，不在发布的镜像里

**升级**（会先自动备份，游戏服务器不停）：

```bash
bash /opt/pterodactyl-pro/install.sh update
```

**全新安装**：

```bash
curl -fsSL https://github.com/acloudpeng/pterodactyl-panel-pro/releases/download/v0.1.3/install.sh -o install.sh && bash install.sh
```

## v0.1.2

安全更新，建议所有用户升级。

- 更新 6 个有安全公告的网页前端依赖：axios、es-toolkit、follow-redirects、i18next、i18next-http-backend、seroval
- 扩展的译文改用新的加载方式，适配升级后的 i18next-http-backend

**升级**（会先自动备份，游戏服务器不停）：

```bash
bash /opt/pterodactyl-pro/install.sh update
```

**全新安装**：

```bash
curl -fsSL https://github.com/acloudpeng/pterodactyl-panel-pro/releases/download/v0.1.2/install.sh -o install.sh && bash install.sh
```

## v0.1.1

安全更新，建议所有用户升级。

- 更新 6 个有安全公告的后端依赖：guzzle、commonmark、jmespath.php、carbon、phpseclib、predis

**升级**（会先自动备份，游戏服务器不停）：

```bash
bash /opt/pterodactyl-pro/install.sh update
```

**全新安装**：

```bash
curl -fsSL https://github.com/acloudpeng/pterodactyl-panel-pro/releases/download/v0.1.1/install.sh -o install.sh && bash install.sh
```

## v0.1.0

第一个测试版，基于 Pterodactyl 2.0 开发分支。建议先在测试服务器上试用，重要数据请做好备份。

- 用户端、管理后台、邮件和报错提示完整汉化，可以切换成英文
- 自带 10 个 Minecraft 模板，优先从国内镜像下载：Paper、Purpur、Folia、原版、Fabric、Forge、NeoForge、Arclight、Velocity、BungeeCord
- 一键部署脚本：安装、更新、备份、恢复、添加节点
- 节点和面板共用域名和端口
- WHMCS 模块，支持客户免密登录面板
- 支持 x86_64 和 aarch64

**安装**（用 root 运行）：

```bash
curl -fsSL https://github.com/acloudpeng/pterodactyl-panel-pro/releases/download/v0.1.0/install.sh -o install.sh && bash install.sh
```

**已知情况**

- 在 Debian 12、Ubuntu 24.04 和 Rocky Linux 9 上测试过，其他系统欢迎反馈
- WHMCS 模块还没有在正式的 WHMCS 上长期运行，上线前请先用测试产品走一遍
- Rust、CS 等其他游戏用的是官方模板，仍然从国外下载
