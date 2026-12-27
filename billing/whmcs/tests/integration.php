<?php

/**
 * 对着真实的面板和 Wings 跑完整的开通流程。
 * 环境变量：PANEL_HOST、PANEL_KEY、PANEL_KEY_READONLY、EGG_NAME、ADMIN_EMAIL、VENDOR_DIR
 */

require getenv('VENDOR_DIR') . '/autoload.php';
require __DIR__ . '/whmcs.php';
require dirname(__DIR__) . '/modules/servers/pterodactylpro/pterodactylpro.php';

use WHMCS\Database\Capsule;

$failures = 0;
function check($name, $ok, $detail = '')
{
    global $failures;
    $failures += $ok ? 0 : 1;
    echo ($ok ? '  通过  ' : '  失败  ') . $name . ($ok || $detail === '' ? '' : '：' . (is_string($detail) ? $detail : json_encode($detail, JSON_UNESCAPED_UNICODE))) . "\n";
}

/** 直接请求面板，不经过模块。 */
function http($url, array $options = [])
{
    $curl = curl_init($url);
    curl_setopt_array($curl, $options + [CURLOPT_RETURNTRANSFER => true, CURLOPT_HEADER => true, CURLOPT_TIMEOUT => 20]);
    $raw = curl_exec($curl);
    $size = curl_getinfo($curl, CURLINFO_HEADER_SIZE);
    $result = ['status' => curl_getinfo($curl, CURLINFO_HTTP_CODE), 'headers' => substr($raw, 0, $size), 'body' => substr($raw, $size)];
    preg_match('/^location:\s*(\S+)/mi', $result['headers'], $match);
    $result['location'] = isset($match[1]) ? preg_replace('#^https?://[^/]+#', '', $match[1]) : '';

    return $result;
}

function api($endpoint, $method = 'GET', $data = null)
{
    $response = http('http://' . getenv('PANEL_HOST') . '/api/application/' . $endpoint, [
        CURLOPT_CUSTOMREQUEST => $method,
        CURLOPT_HTTPHEADER => ['Authorization: Bearer ' . getenv('PANEL_KEY'), 'Accept: application/json', 'Content-Type: application/json'],
    ] + ($data === null ? [] : [CURLOPT_POSTFIELDS => json_encode($data)]));

    return json_decode($response['body'], true);
}

$run = random_int(100000, 899999);
$clients = [];
/** 模拟 WHMCS 传给模块的参数。 */
function service($offset, $client, $email, array $extra = [])
{
    global $run, $egg, $location;
    $id = $run * 10 + $offset;
    if (!Capsule::table('tblhosting')->where('id', $id)->exists()) {
        Capsule::table('tblhosting')->insert(['id' => $id, 'userid' => $run + $client]);
    }

    return $extra + [
        'serviceid' => $id, 'userid' => $run + $client, 'moduletype' => 'pterodactylpro', 'password' => 'NewPassw0rd-' . $run,
        'serverhostname' => getenv('PANEL_HOST'), 'serverip' => '', 'serversecure' => false, 'serverport' => '80', 'serverpassword' => getenv('PANEL_KEY'),
        'clientsdetails' => ['id' => $run + $client, 'email' => $email, 'firstname' => '小明', 'lastname' => ''],
        'configoption1' => '150', 'configoption2' => '3072', 'configoption3' => '1024', 'configoption4' => '0', 'configoption5' => (string) $location,
        'configoption6' => '', 'configoption8' => (string) $egg, 'configoption9' => '500', 'configoption14' => '1', 'configoption17' => '2', 'configoption18' => '3',
        'configoptions' => [], 'customfields' => [],
    ];
}

echo '== PHP ' . PHP_VERSION . "，编号 $run\n";

echo "连接和产品设置\n";
$base = ['serverhostname' => getenv('PANEL_HOST'), 'serverip' => '', 'serversecure' => false, 'serverport' => '80', 'serverpassword' => getenv('PANEL_KEY')];
$result = pterodactylpro_TestConnection($base);
check('连接测试成功', $result['success'], $result);
$result = pterodactylpro_TestConnection(['serverpassword' => 'ptla_wrong'] + $base);
check('密钥错误时给出中文提示', !$result['success'] && strpos($result['error'], 'API 密钥') !== false, $result);
$result = pterodactylpro_TestConnection(['serverhostname' => 'no-such-host.invalid'] + $base);
check('连不上时给出中文提示', !$result['success'] && strpos($result['error'], '连接不上面板') !== false, $result);
$eggs = pterodactylpro_EggLoader($base);
$egg = key(array_filter($eggs, function ($name) {
    return strpos($name, getenv('EGG_NAME')) === 0;
}));
check('预设下拉框能列出 ' . getenv('EGG_NAME'), (int) $egg > 0, $eggs);
$locations = pterodactylpro_LocationLoader($base);
$location = key($locations);
check('地域下拉框有内容', (int) $location > 0, $locations);
check('配置项不超过 WHMCS 的 24 个上限', count(pterodactylpro_ConfigOptions()) <= 24);

echo "开通\n";
$email = "client$run@example.com";
$service = service(1, 0, $email);
$missing = pterodactylpro_CreateAccount(['configoption3' => ''] + $service);
check('漏填内存时拒绝开通，不会送出无限内存', strpos($missing, '内存') !== false, $missing);
$created = pterodactylpro_CreateAccount($service);
check('开通成功', $created === 'success', $created);
$server = api('servers/external/' . $service['serviceid'])['attributes'];
check('资源和产品设置一致', $server['limits']['memory'] === 1024 && $server['limits']['cpu'] === 150 && $server['limits']['disk'] === 3072 && $server['feature_limits'] === ['databases' => 1, 'allocations' => 3, 'backups' => 2], $server);
$row = Capsule::table('tblhosting')->where('id', $service['serviceid'])->first();
check('连接地址写回 WHMCS，使用节点别名', preg_match('/^play\.example\.com:\d+$/', $row->dedicatedip) === 1, $row);
check('WHMCS 不保存密码', $row->password === '', $row);
$user = api('users/' . $server['user'])['attributes'];
check('面板账号已关联客户，只有名没有姓也能创建', $user['external_id'] === (string) $service['clientsdetails']['id'] && $user['first_name'] === '小明', $user);
$again = pterodactylpro_CreateAccount($service);
check('重复开通会被拒绝', strpos($again, '已经开通') !== false, $again);

echo "免密登录\n";
$login = pterodactylpro_ServiceSingleSignOn($service);
check('拿到登录地址', $login['success'] === true, $login);
$jar = tempnam('/tmp', 'jar');
$response = http($login['redirectTo'], [CURLOPT_COOKIEJAR => $jar, CURLOPT_COOKIEFILE => $jar]);
check('打开后直接进入服务器页面', $response['status'] === 302 && $response['location'] === '/server/' . $server['identifier'], $response);
$accountUrl = 'http://' . getenv('PANEL_HOST') . '/api/client/account';
$jsonHeaders = [CURLOPT_HTTPHEADER => ['Accept: application/json', 'Referer: http://' . getenv('PANEL_HOST') . '/']];
$account = http($accountUrl, [CURLOPT_COOKIEFILE => $jar] + $jsonHeaders);
$accountData = json_decode($account['body'], true);
check('登录的是客户本人', $account['status'] === 200 && $accountData['attributes']['email'] === $email, $account);
$jar2 = tempnam('/tmp', 'jar');
$response = http($login['redirectTo'], [CURLOPT_COOKIEJAR => $jar2, CURLOPT_COOKIEFILE => $jar2]);
$account = http($accountUrl, [CURLOPT_COOKIEFILE => $jar2] + $jsonHeaders);
check('同一个地址不能用第二次', $response['location'] === '/auth/login' && $account['status'] === 401, [$response, $account['status']]);
$stranger = service(1, 5, 'stranger@example.com');
check('别的客户不能登录这台服务器', pterodactylpro_ServiceSingleSignOn($stranger)['success'] === false);
$readonly = pterodactylpro_ServiceSingleSignOn(['serverpassword' => getenv('PANEL_KEY_READONLY')] + $service);
check('没有用户写入权限的密钥不能签发登录', $readonly['success'] === false, $readonly);
$token = substr($login['redirectTo'], -64);
$log = implode("\n", $GLOBALS['moduleLog']);
check('日志里没有登录令牌、密钥和密码', strpos($log, $token) === false && strpos($log, getenv('PANEL_KEY')) === false && strpos($log, $service['password']) === false);

echo "客户页面\n";
$render = function (array $params) {
    $area = pterodactylpro_ClientArea($params);
    $smarty = new Smarty();
    $smarty->setCompileDir(sys_get_temp_dir() . '/smarty' . getmypid());
    $smarty->assign($area['vars']);

    return $smarty->fetch(dirname(__DIR__) . '/modules/servers/pterodactylpro/' . $area['templatefile'] . '.tpl');
};
api('servers/' . $server['id'] . '/details', 'PATCH', ['name' => '<script>alert(1)</script>', 'user' => $server['user'], 'external_id' => $server['external_id']]);
$html = $render($service);
check('显示地址和登录按钮', strpos($html, $row->dedicatedip) !== false && strpos($html, 'dosinglesignon=1') !== false && strpos($html, '一键登录面板') !== false, $html);
check('服务器名称里的脚本被转义', strpos($html, '<script>') === false && strpos($html, '&lt;script&gt;') !== false, $html);
PterodactylPro\Lang::load('english');
check('英文界面', strpos($render($service), 'Log in to panel') !== false);
PterodactylPro\Lang::load('chinese');
check('面板连不上时客户看不到技术报错', strpos($render(['serverhostname' => 'no-such-host.invalid'] + $service), '暂时无法获取') !== false);

echo "等待真实安装完成\n";
$start = time();
do {
    sleep(2);
    $server = api('servers/external/' . $service['serviceid'])['attributes'];
} while ($server['status'] === 'installing' && time() - $start < 50);
check('Wings 安装完成（' . (time() - $start) . ' 秒）', $server['status'] === null, $server['status']);

echo "暂停、升级、改密码\n";
check('暂停', pterodactylpro_SuspendAccount($service) === 'success' && api('servers/' . $server['id'])['attributes']['suspended'] === true);
check('重复暂停不报错', pterodactylpro_SuspendAccount($service) === 'success');
check('恢复', pterodactylpro_UnsuspendAccount($service) === 'success' && api('servers/' . $server['id'])['attributes']['suspended'] === false);
$upgraded = pterodactylpro_ChangePackage(['configoption3' => '2048', 'configoptions' => ['backups' => '5']] + $service);
$after = api('servers/' . $server['id'])['attributes'];
check('升级内存，可配置选项优先', $upgraded === 'success' && $after['limits']['memory'] === 2048 && $after['feature_limits']['backups'] === 5, [$upgraded, $after['limits']]);
check('升级后镜像和启动命令不变', $after['container']['image'] === $server['container']['image'] && $after['container']['startup_command'] === $server['container']['startup_command']);
$changed = pterodactylpro_ChangePassword($service);
check('客户能改自己的面板密码', $changed === 'success', $changed);

echo "邮箱相同但没有关联的账号\n";
$attack = service(2, 1, getenv('ADMIN_EMAIL'));
$created = pterodactylpro_CreateAccount($attack);
check('用管理员邮箱下单：能开通', $created === 'success', $created);
check('　但不能改管理员密码', strpos(pterodactylpro_ChangePassword($attack), '没有和您的客户账号关联') !== false);
check('　不能登录管理员账号', pterodactylpro_ServiceSingleSignOn($attack)['success'] === false);
check('　后台也不能误把管理员关联给客户', strpos(pterodactylpro_LinkClient($attack), '管理员') !== false);
$victim = api('users', 'POST', ['email' => "victim$run@example.com", 'username' => "victim$run", 'first_name' => 'V', 'last_name' => 'V'])['attributes'];
$claim = service(3, 2, strtoupper($victim['email']));
check('用普通用户的邮箱下单：能开通，不自动关联', pterodactylpro_CreateAccount($claim) === 'success' && api('users/' . $victim['id'])['attributes']['external_id'] === null);
check('　不能改密码或登录', pterodactylpro_ChangePassword($claim) !== 'success' && pterodactylpro_ServiceSingleSignOn($claim)['success'] === false);
$fields = implode(' ', pterodactylpro_AdminServicesTabFields($claim));
check('　后台提示未关联', strpos($fields, '未关联') !== false, $fields);
check('　客户页面不泄露用户名', strpos($render($claim), $victim['username']) === false);
$linked = pterodactylpro_LinkClient($claim);
check('　管理员手动关联后可以登录', $linked === 'success' && pterodactylpro_ServiceSingleSignOn($claim)['success'] === true, $linked);
$other = service(4, 3, $victim['email']);
check('已关联别的客户的邮箱不能再开通', strpos(pterodactylpro_CreateAccount($other), '另一个客户') !== false);

echo "删除\n";
foreach ([$service, $attack, $claim] as $item) {
    $terminated = pterodactylpro_TerminateAccount($item);
    check('删除服务 ' . $item['serviceid'], $terminated === 'success' && !isset(api('servers/external/' . $item['serviceid'])['attributes']), $terminated);
}
check('已经删除的再删一次视为成功', pterodactylpro_TerminateAccount($service) === 'success');
$wrongHost = pterodactylpro_TerminateAccount(['serverhostname' => getenv('PANEL_HOST') . '/wrong-path'] + $service);
check('面板地址填错时不会误报删除成功', $wrongHost !== 'success', $wrongHost);
api('users/' . $user['id'], 'DELETE');
api('users/' . $victim['id'], 'DELETE');

echo $failures === 0 ? "\n全部通过\n" : "\n$failures 项失败\n";
exit($failures === 0 ? 0 : 1);
