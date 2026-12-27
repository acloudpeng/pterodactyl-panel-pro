# 翼龙面板pro 的本地化

## 中文界面

| 位置 | 内容 |
|---|---|
| `resources/scripts/pro/zh.json` | 界面文案。`strings` 是通用译文，`files` 是某个文件专用的译文 |
| `resources/pro/messages.zh.json` | 后端返回的提示。`{}` 匹配任意内容 |
| `resources/pro/egg-variables.zh.json` | 官方 Minecraft 模板的启动变量 |
| `resources/lang/zh/`、`resources/lang/zh.json` | Laravel 语言包和邮件 |

源码里的英文不改。构建时，`scripts/pro/translate-plugin.mjs` 把词典里有的文案换成查词典的调用，所以同一份构建同时支持中文和英文。

新安装默认使用中文，可以用 `APP_LOCALE=en` 改回英文。已有用户的语言由管理员在后台“用户”里修改。

守护进程（`api/remote`）和计费系统（`api/application`）的接口保持英文原文。

### 改译文

直接修改上面的 JSON 文件，然后重新构建前端。

### 合并官方更新之后

```bash
node scripts/pro/check-translations.mjs
```

它会列出缺少的译文和不再使用的译文。确认剩下的确实不需要翻译（例如标识符、文件名）之后，加 `--accept` 记录下来。

### 署名

部分译文来自 [Pterodactyl China](https://pterodactyl.top)（[pterodactyl-china/panel](https://github.com/pterodactyl-china/panel)，Copyright (c) 2018 - 2026 ValiantShishu <vlssu@vlssu.com>，MIT 许可证），并做了修改。按对方要求，使用这些译文时请保留署名。

## 国内镜像源的 Minecraft 预设

脚本在 `resources/pro/eggs/`，预设的名称、变量等在 `scripts/pro/build-eggs.mjs`。修改后重新生成：

```bash
node scripts/pro/build-eggs.mjs
```

生成的文件在 `database/Seeders/eggs/pro/`，不要直接修改。新装的面板用它们代替官方的 Minecraft 预设；从官方面板迁移过来的，原有预设保留。

- 先从 [FastMirror 无极镜像](https://www.fastmirror.net) 和 [BMCLAPI](https://bmclapi2.bangbang93.com) 下载，失败时换官方源，每个文件都检查完整性。两个都是公益服务：BMCLAPI 要求在可见的位置标明来源（安装日志开头已标明），FastMirror 每个 IP 每小时限 200 次请求。
- Paper、Forge 等第一次启动或安装时还会去国外下载原版服务端和依赖，脚本会提前从镜像下载好。
- 官方 Java 8 镜像认不出容器的内存上限，会按整台机器的内存分配，所以启动命令里写明了 `-Xmx`。
- Wings 不检查安装脚本是否成功，失败时脚本会在服务器文件里留下 `安装失败.txt`。
- Arclight 第一次启动会自己下载依赖，需要能访问 `piston-meta.mojang.com`。

## 设置

在 `.env` 里修改，说明见 `config/pro.php`。

| 名称 | 默认值 | 作用 |
|---|---|---|
| `PRO_GHCR_MIRROR` | `ghcr.nju.edu.cn` | 节点从这里拉取 `ghcr.io` 的游戏镜像，留空使用官方地址 |
| `PRO_MIRROR_EGGS` | `true` | 关闭后安装官方的 Minecraft 预设 |
| `PRO_LOCAL_NODE` | 空 | 由一键部署填写，面板用内部地址连接同一台机器上的节点 |
