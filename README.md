# 翼龙面板pro

[![检查](https://github.com/acloudpeng/pterodactyl-panel-pro/actions/workflows/check.yml/badge.svg)](https://github.com/acloudpeng/pterodactyl-panel-pro/actions/workflows/check.yml)
[![Release](https://img.shields.io/github/v/release/acloudpeng/pterodactyl-panel-pro?label=%E7%89%88%E6%9C%AC)](https://github.com/acloudpeng/pterodactyl-panel-pro/releases)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

翼龙面板（Pterodactyl 2.0）中文增强版，用来搭建和管理 Minecraft 等游戏服务器。

在官方面板的基础上做了汉化，换成国内镜像源，加了一键部署脚本和 WHMCS 对接，国内服务器装好就能开服。

![控制台](docs/console.png)

## 功能

- **完整汉化**：用户端、管理后台、邮件和报错提示都是中文，也能切换成英文
- **国内镜像源**：游戏核心和容器镜像从国内下载，镜像出问题时自动换回官方源
- **一键部署**：一条命令装好面板、数据库和节点
- **一个域名搞定**：节点和面板共用域名和端口，不用再单独开 8080、申请证书
- **Minecraft 模板**：Paper、Purpur、Folia、原版、Fabric、Forge、NeoForge、Arclight、Velocity、BungeeCord，1.7.10、1.12.2 的老整合包也能开
- **对接 WHMCS**：自动开通、暂停、升级和删除服务器，客户可以从 WHMCS 直接登录面板
- **兼容官方**：使用官方原版 Wings，官方的预设和扩展都能用，会持续合并官方更新

![Minecraft 模板](docs/eggs.png)

## 安装

需要一台 Linux 服务器（Debian、Ubuntu、Rocky 等），2 GB 以上内存。用 root 运行：

```bash
curl -fsSL https://github.com/acloudpeng/pterodactyl-panel-pro/releases/latest/download/install.sh -o install.sh && bash install.sh
```

国内服务器连不上 GitHub 时，用 Gitee 下载：

```bash
curl -fsSL https://gitee.com/hbnjp/pterodactyl-panel-pro/raw/master/install.sh -o install.sh && bash install.sh
```

按提示填写域名或 IP，装完会显示网址和管理员密码。Docker 会自动装好，国内服务器自动使用国内镜像。

已经装了宝塔或 1Panel，或者想用 https、添加更多节点，看[部署文档](deploy/README.md)。

### 从源码构建

```bash
git clone https://github.com/acloudpeng/pterodactyl-panel-pro.git
cd pterodactyl-panel-pro
docker build -t panel panel
docker build -f deploy/Dockerfile --build-context deploy=deploy --build-arg PANEL=panel -t pterodactyl-panel-pro:local billing
PANEL_IMAGE=pterodactyl-panel-pro:local bash deploy/install.sh
```

## 文档

- [部署、更新、备份、添加节点](deploy/README.md)
- [WHMCS 对接](billing/README.md)
- [汉化和模板维护](panel/resources/pro/README.md)
- [更新记录](CHANGELOG.md)

## 参与开发

有问题或建议欢迎提 [Issue](https://github.com/acloudpeng/pterodactyl-panel-pro/issues)，也欢迎直接提 PR。`dev` 目录里有本地开发环境和测试脚本。

合并官方更新：

```bash
git subtree pull --prefix=panel --squash https://github.com/pterodactyl/panel.git 2.0-develop
```

## 致谢

- [Pterodactyl](https://github.com/pterodactyl/panel)
- [Pterodactyl China](https://github.com/pterodactyl-china/panel)：部分中文译文来自翼龙面板中国社区
- [pterodactyl/whmcs](https://github.com/pterodactyl/whmcs)
- [FastMirror 无极镜像](https://www.fastmirror.net)、[BMCLAPI](https://bmclapi2.bangbang93.com)、[南京大学开源镜像站](https://mirrors.nju.edu.cn)

## 开源协议

[MIT](LICENSE)

本项目是社区版本，不是 Pterodactyl 官方出品。
