# 翼龙面板pro 计费系统对接

| 目录 | 内容 |
|---|---|
| `whmcs/modules/servers/pterodactylpro` | WHMCS 开通模块（中文、英文） |
| `panel-extension` | 面板扩展，提供客户免密登录 |

需要面板 2.0 或更高版本，WHMCS 所在服务器需要 PHP 7.4 或更高版本。

## 安装

### 1. 面板

把 `panel-extension` 目录放到面板服务器上，在面板目录运行：

```bash
php artisan p:extension:install /path/to/panel-extension --enable
```

不装扩展也能开通服务器，只是客户不能免密登录。

在面板后台创建一个 Application API 密钥，只需要这些权限：

| 资源 | 权限 |
|---|---|
| 用户、服务器 | 读写 |
| 预设、地域、节点、端口 | 只读 |
| 其他 | 无 |

不要给全部权限。权限越小，WHMCS 被入侵时面板受到的影响越小。

### 2. WHMCS

1. 把 `whmcs/modules` 目录合并到 WHMCS 的 `modules` 目录。
2. 在“系统设置 → 服务器”里添加服务器，类型选“翼龙面板pro”。主机名填面板的公开域名，密码填 API 密钥，用户名留空。面板使用 HTTPS 时勾选“安全连接”。
3. 点“测试连接”，成功后保存，并建一个包含它的服务器组。
4. 新建产品，模块选“翼龙面板pro”，选择服务器组，填写资源配置。

## 可配置选项

可配置选项和自定义字段可以覆盖产品设置，名称用下面的键名，例如 `memory|内存`：

`cpu` `disk` `memory` `swap` `location_id` `dedicated_ip` `egg_id` `io` `port_range` `startup` `image` `databases` `server_name` `oom_disabled` `backups` `allocations` `deploy_tags` `threads` `username`

也可以用预设的变量名，例如 `MINECRAFT_VERSION|游戏版本`。

## 面板账号和客户的关联

模块新建的面板账号会自动关联到客户。如果面板里已经有相同邮箱的账号，服务器会开在那个账号下，但**不会自动关联**，因为 WHMCS 里的邮箱不一定验证过。

未关联的客户不能免密登录，也不能在 WHMCS 里改面板密码。确认账号确实属于该客户后，在 WHMCS 后台的服务页面点“关联面板账号”。面板管理员账号不能关联。

开启了两步验证的客户会被带到面板登录页，照常登录。

## 从官方模块切换

前 18 个配置项的顺序和官方模块一致，产品改用本模块后原来的设置仍然对应。官方模块创建的账号已经带有客户编号，不需要重新关联。

## 测试

模块对着真实的面板和 Wings 测试过，还没有在正式的 WHMCS 上长期运行，上线前请先建一个测试产品走一遍。

见 `dev/`。`dev/test-whmcs.sh` 会对着真实的面板和 Wings 跑完整流程。

## 许可

MIT。WHMCS 模块参考了 [pterodactyl/whmcs](https://github.com/pterodactyl/whmcs)，版权归 Stepan Fedotov 所有，许可全文在模块目录的 `LICENSE`。
