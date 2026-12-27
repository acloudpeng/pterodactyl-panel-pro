<?php

/**
 * 翼龙面板pro 的 WHMCS 开通模块。
 *
 * 配置项的顺序和部分行为参考了官方模块 pterodactyl/whmcs：
 * Copyright (c) 2018-2019 Stepan Fedotov <stepan@crident.com>，MIT 许可，全文见 LICENSE。
 */

if (!defined('WHMCS')) {
    die('This file cannot be accessed directly');
}

require_once __DIR__ . '/lib/ApiException.php';
require_once __DIR__ . '/lib/Lang.php';
require_once __DIR__ . '/lib/Api.php';
require_once __DIR__ . '/lib/Provisioner.php';

use PterodactylPro\Api;
use PterodactylPro\Lang;
use PterodactylPro\Provisioner;
use WHMCS\Database\Capsule;

pterodactylpro_loadLanguage();

/** 后台用管理员的语言，前台用客户当前选择的语言，都没有时用系统默认语言。 */
function pterodactylpro_loadLanguage()
{
    $language = '';
    try {
        if (defined('ADMINAREA') && !empty($_SESSION['adminid'])) {
            $language = (string) Capsule::table('tbladmins')->where('id', $_SESSION['adminid'])->value('language');
        } elseif (!empty($_SESSION['Language'])) {
            $language = (string) $_SESSION['Language'];
        }
        if ($language === '') {
            $language = (string) Capsule::table('tblconfiguration')->where('setting', 'Language')->value('value');
        }
    } catch (\Throwable $e) {
        $language = '';
    }

    Lang::load($language !== '' ? $language : 'chinese');
}

function pterodactylpro_baseUrl(array $params)
{
    $host = trim((string) ($params['serverhostname'] ?: $params['serverip']));
    // 有些管理员会连协议一起填进来。
    $host = rtrim(preg_replace('#^https?://#i', '', $host), '/');
    if ($host === '') {
        throw new \RuntimeException(Lang::get('error_hostname'));
    }

    $secure = !empty($params['serversecure']);
    $port = isset($params['serverport']) ? (int) $params['serverport'] : 0;
    if ($port > 0 && $port !== ($secure ? 443 : 80) && strpos($host, ':') === false) {
        $host .= ':' . $port;
    }

    return ($secure ? 'https://' : 'http://') . $host;
}

function pterodactylpro_provisioner(array $params)
{
    $key = trim((string) $params['serverpassword']);

    return new Provisioner(new Api(
        pterodactylpro_baseUrl($params),
        $key,
        function ($action, $request, $response) use ($key, $params) {
            // 免密登录地址等同于密码，不能写进日志。
            $response = preg_replace('#(billing-bridge\\\\?/login\\\\?/)[A-Za-z0-9]{64}#', '$1***', $response);
            $password = isset($params['password']) ? (string) $params['password'] : '';
            logModuleCall('pterodactylpro', $action, $request, $response, '', array_filter([$key, $password]));
        }
    ));
}

/** 执行一个模块动作，按 WHMCS 的约定返回 success 或错误信息。 */
function pterodactylpro_run(array $params, callable $action)
{
    try {
        $action(pterodactylpro_provisioner($params), (string) $params['serviceid'], (string) $params['clientsdetails']['id']);
    } catch (\Throwable $e) {
        return $e->getMessage();
    }

    return 'success';
}

function pterodactylpro_MetaData()
{
    return [
        'DisplayName' => Lang::get('module_name'),
        'APIVersion' => '1.1',
        'RequiresServer' => true,
        'DefaultNonSSLPort' => '80',
        'DefaultSSLPort' => '443',
        'ServiceSingleSignOnLabel' => Lang::get('login_button'),
    ];
}

/** 前 18 项的顺序和官方模块一致，从官方模块切换过来时已有的产品设置仍然正确。不要调整顺序。 */
function pterodactylpro_ConfigOptions()
{
    $field = function ($name, array $extra = []) {
        return $extra + [
            'FriendlyName' => Lang::get('option_' . $name),
            'Description' => Lang::get('option_' . $name . '_help'),
            'Type' => 'text',
            'Size' => 25,
            'SimpleMode' => true,
        ];
    };
    $reserved = ['FriendlyName' => Lang::get('option_reserved'), 'Description' => Lang::get('option_reserved_help'), 'Type' => 'text', 'Size' => 10];

    return [
        'cpu' => $field('cpu', ['Default' => '100']),
        'disk' => $field('disk', ['Default' => '10240']),
        'memory' => $field('memory', ['Default' => '2048']),
        'swap' => $field('swap', ['Default' => '0']),
        'location_id' => $field('location_id', ['Loader' => 'pterodactylpro_LocationLoader']),
        'dedicated_ip' => $field('dedicated_ip', ['Type' => 'yesno', 'SimpleMode' => false]),
        'nest_id' => $reserved,
        'egg_id' => $field('egg_id', ['Loader' => 'pterodactylpro_EggLoader']),
        'io' => $field('io', ['Default' => '500', 'SimpleMode' => false]),
        'pack_id' => $reserved,
        'port_range' => $field('port_range'),
        'startup' => $field('startup', ['SimpleMode' => false]),
        'image' => $field('image', ['SimpleMode' => false]),
        'databases' => $field('databases', ['Default' => '0']),
        'server_name' => $field('server_name', ['SimpleMode' => false]),
        'oom_disabled' => $field('oom_disabled', ['Type' => 'yesno', 'SimpleMode' => false]),
        'backups' => $field('backups', ['Default' => '0']),
        'allocations' => $field('allocations', ['Default' => '0']),
        'deploy_tags' => $field('deploy_tags', ['SimpleMode' => false]),
        'threads' => $field('threads', ['SimpleMode' => false]),
    ];
}

function pterodactylpro_LocationLoader(array $params)
{
    return pterodactylpro_provisioner($params)->locations();
}

function pterodactylpro_EggLoader(array $params)
{
    return pterodactylpro_provisioner($params)->eggs();
}

/**
 * 读取配置的函数。优先级：可配置选项 > 自定义字段 > 产品的模块设置 > 默认值。
 * 可配置选项和自定义字段的名称用配置项的键名（如 memory）或预设变量名（如 MINECRAFT_VERSION）。
 */
function pterodactylpro_optionReader(array $params)
{
    $positions = array_flip(array_keys(pterodactylpro_ConfigOptions()));

    return function ($key, $default = null) use ($params, $positions) {
        foreach (['configoptions', 'customfields'] as $source) {
            if (isset($params[$source][$key]) && $params[$source][$key] !== '') {
                return $params[$source][$key];
            }
        }

        if (isset($positions[$key])) {
            $name = 'configoption' . ($positions[$key] + 1);
            if (isset($params[$name]) && $params[$name] !== '') {
                return $params[$name];
            }
        }

        return $default;
    };
}

function pterodactylpro_TestConnection(array $params)
{
    try {
        pterodactylpro_provisioner($params)->testConnection();
    } catch (\Throwable $e) {
        return ['success' => false, 'error' => $e->getMessage()];
    }

    return ['success' => true, 'error' => ''];
}

function pterodactylpro_CreateAccount(array $params)
{
    return pterodactylpro_run($params, function (Provisioner $provisioner, $serviceId, $clientId) use ($params) {
        $option = pterodactylpro_optionReader($params);
        $result = $provisioner->create($serviceId, [
            'id' => $clientId,
            'email' => $params['clientsdetails']['email'],
            'first_name' => (string) $params['clientsdetails']['firstname'],
            'last_name' => (string) $params['clientsdetails']['lastname'],
            'username' => $option('username'),
        ], $option);

        // WHMCS 预先生成的用户名和密码与面板无关，留着会误导客户。
        Capsule::table('tblhosting')->where('id', $params['serviceid'])->update([
            'dedicatedip' => $result['address'],
            'username' => $result['username'],
            'password' => '',
        ]);
    });
}

function pterodactylpro_SuspendAccount(array $params)
{
    return pterodactylpro_run($params, function (Provisioner $provisioner, $serviceId) {
        $provisioner->suspend($serviceId);
    });
}

function pterodactylpro_UnsuspendAccount(array $params)
{
    return pterodactylpro_run($params, function (Provisioner $provisioner, $serviceId) {
        $provisioner->unsuspend($serviceId);
    });
}

function pterodactylpro_TerminateAccount(array $params)
{
    return pterodactylpro_run($params, function (Provisioner $provisioner, $serviceId) use ($params) {
        $provisioner->terminate($serviceId);
        Capsule::table('tblhosting')->where('id', $params['serviceid'])->update(['dedicatedip' => '']);
    });
}

function pterodactylpro_ChangePackage(array $params)
{
    return pterodactylpro_run($params, function (Provisioner $provisioner, $serviceId) use ($params) {
        $provisioner->changePackage($serviceId, pterodactylpro_optionReader($params));
    });
}

function pterodactylpro_ChangePassword(array $params)
{
    return pterodactylpro_run($params, function (Provisioner $provisioner, $serviceId, $clientId) use ($params) {
        $provisioner->changePassword($serviceId, $clientId, (string) $params['password']);
        // 密码只存在面板里，不在 WHMCS 留副本。
        Capsule::table('tblhosting')->where('id', $params['serviceid'])->update(['password' => '']);
    });
}

function pterodactylpro_ServiceSingleSignOn(array $params)
{
    try {
        $url = pterodactylpro_provisioner($params)->loginUrl((string) $params['serviceid'], (string) $params['clientsdetails']['id']);
    } catch (\Throwable $e) {
        return ['success' => false, 'errorMsg' => $e->getMessage()];
    }

    return ['success' => true, 'redirectTo' => $url];
}

function pterodactylpro_AdminCustomButtonArray()
{
    return [Lang::get('admin_link_client') => 'LinkClient'];
}

function pterodactylpro_LinkClient(array $params)
{
    return pterodactylpro_run($params, function (Provisioner $provisioner, $serviceId, $clientId) {
        $provisioner->linkClient($serviceId, $clientId);
    });
}

function pterodactylpro_AdminServicesTabFields(array $params)
{
    try {
        $provisioner = pterodactylpro_provisioner($params);
        $server = $provisioner->findServer((string) $params['serviceid']);
        if ($server === null) {
            return [Lang::get('admin_server') => Lang::get('admin_none')];
        }

        $user = $provisioner->user((int) $server['user']);
        $linked = $provisioner->isLinked($user, (string) $params['clientsdetails']['id']);
        $escape = function ($value) {
            return htmlspecialchars((string) $value, ENT_QUOTES, 'UTF-8');
        };
        $url = pterodactylpro_baseUrl($params) . '/panel/servers/' . (int) $server['id'];

        return [
            Lang::get('admin_server') => sprintf('<a href="%s" target="_blank" rel="noopener">%s</a>', $escape($url), $escape($server['name'] . ' (#' . $server['id'] . ')')),
            Lang::get('admin_account') => $escape($user['username'] . ' <' . $user['email'] . '>') . '<br>' . $escape(Lang::get($linked ? 'admin_linked' : 'admin_not_linked')),
        ];
    } catch (\Throwable $e) {
        return [Lang::get('admin_server') => htmlspecialchars($e->getMessage(), ENT_QUOTES, 'UTF-8')];
    }
}

function pterodactylpro_ClientArea(array $params)
{
    $vars = ['text' => Lang::all(), 'notice' => '', 'rows' => [], 'loginUrl' => '', 'panelUrl' => ''];

    try {
        $provisioner = pterodactylpro_provisioner($params);
        $server = $provisioner->findServer((string) $params['serviceid']);
        if ($server === null) {
            $vars['notice'] = Lang::get('client_not_ready');
        } else {
            $limit = function ($value, $unit) {
                return (int) $value === 0 ? Lang::get('client_unlimited') : $value . $unit;
            };
            $status = $server['status'] === null ? 'normal' : (string) $server['status'];
            $status = $status === 'reinstall_failed' ? 'install_failed' : $status;
            $user = $provisioner->user((int) $server['user']);
            $linked = $provisioner->isLinked($user, (string) $params['clientsdetails']['id']);

            $vars['rows'] = [
                Lang::get('client_name') => $server['name'],
                Lang::get('client_status') => Lang::get('status_' . $status),
                Lang::get('client_memory') => $limit($server['limits']['memory'], ' MB'),
                Lang::get('client_cpu') => $limit($server['limits']['cpu'], '%'),
                Lang::get('client_disk') => $limit($server['limits']['disk'], ' MB'),
            ];
            $address = (string) Capsule::table('tblhosting')->where('id', $params['serviceid'])->value('dedicatedip');
            if ($address !== '') {
                $vars['rows'] = array_slice($vars['rows'], 0, 2, true) + [Lang::get('client_address') => $address] + $vars['rows'];
            }
            if ($linked) {
                $vars['rows'][Lang::get('client_username')] = $user['username'];
                $vars['loginUrl'] = 'clientarea.php?action=productdetails&id=' . (int) $params['serviceid'] . '&dosinglesignon=1';
            } else {
                // 不显示用户名：账号可能属于别人。
                $vars['notice'] = Lang::get('error_not_linked');
            }
            $vars['panelUrl'] = pterodactylpro_baseUrl($params) . '/server/' . $server['identifier'];
        }
    } catch (\Throwable $e) {
        // 客户看不懂也不该看到接口报错，详情在模块日志里。
        $vars['notice'] = Lang::get('client_unavailable');
    }

    return ['templatefile' => 'clientarea', 'vars' => $vars];
}
