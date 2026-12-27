<?php

namespace PterodactylPro;

/**
 * 开通、暂停、升降配等业务逻辑。
 *
 * 只和面板接口打交道，不调用 WHMCS 的任何函数，其他计费系统可以直接复用。
 * 服务和客户用 external_id 对应：服务器的 external_id 是计费系统的服务 ID，
 * 用户的 external_id 是计费系统的客户 ID。
 */
class Provisioner
{
    /** @var Api */
    private $api;

    public function __construct(Api $api)
    {
        $this->api = $api;
    }

    /** 服务对应的服务器，不存在时返回 null。 */
    public function findServer(string $serviceId): ?array
    {
        $server = $this->api->find('servers/external/' . rawurlencode($serviceId));

        return $server === null ? null : $server['attributes'];
    }

    public function user(int $userId): array
    {
        return $this->api->get('users/' . $userId)['attributes'];
    }

    /**
     * 开通服务器。
     *
     * @param array{id: string, email: string, first_name: string, last_name: string, username: ?string} $client
     * @param callable(string, mixed=): mixed $option 读取产品配置：fn($key, $default)
     * @return array{address: string, username: string}
     */
    public function create(string $serviceId, array $client, callable $option): array
    {
        if ($this->findServer($serviceId) !== null) {
            throw new \RuntimeException(Lang::get('error_exists'));
        }

        $egg = $this->egg($this->requiredId($option, 'egg_id'));
        $user = $this->findOrCreateUser($client);

        $deploy = [
            'locations' => array_map('intval', $this->split($option('location_id', ''))),
            'dedicated_ip' => $this->enabled($option('dedicated_ip')),
            'port_range' => $this->split($option('port_range', '')),
        ];
        $tags = $this->split($option('deploy_tags', ''));
        if ($tags !== []) {
            $deploy['tags'] = $tags;
        }

        $server = $this->api->post('servers?include=allocations', [
            'name' => (string) $option('server_name', 'Server ' . $serviceId),
            'external_id' => $serviceId,
            'user' => $user['id'],
            'egg' => $egg['id'],
            'docker_image' => (string) $option('image', $egg['docker_image']),
            'startup' => (string) $option('startup', $egg['startup']),
            'environment' => $this->environment($egg, $option, []),
            'oom_disabled' => $this->enabled($option('oom_disabled')),
            'limits' => $this->limits($option),
            'feature_limits' => $this->featureLimits($option),
            'deploy' => $deploy,
            'start_on_completion' => true,
        ])['attributes'];

        return ['address' => $this->address($server), 'username' => $user['username']];
    }

    public function suspend(string $serviceId): void
    {
        $this->api->post('servers/' . $this->requireServer($serviceId)['id'] . '/suspend');
    }

    public function unsuspend(string $serviceId): void
    {
        $this->api->post('servers/' . $this->requireServer($serviceId)['id'] . '/unsuspend');
    }

    /** 删除服务器。面板上已经没有这台服务器时视为成功，否则计费系统会一直重试。 */
    public function terminate(string $serviceId): void
    {
        $server = $this->findServer($serviceId);
        if ($server !== null) {
            $this->api->delete('servers/' . $server['id']);
        }
    }

    /** 升降配。客户自己改过的启动变量会保留。 */
    public function changePackage(string $serviceId, callable $option): void
    {
        $server = $this->requireServer($serviceId);
        $egg = $this->egg($this->requiredId($option, 'egg_id'));

        $this->api->patch('servers/' . $server['id'] . '/build', [
            'allocation' => $server['allocation'],
            'oom_disabled' => $this->enabled($option('oom_disabled')),
            'limits' => $this->limits($option),
            'feature_limits' => $this->featureLimits($option),
        ]);

        // 换了预设时必须用新预设的镜像和启动命令，旧的不适用。
        $sameEgg = (int) $server['egg'] === (int) $egg['id'];
        $container = $server['container'];
        $this->api->patch('servers/' . $server['id'] . '/startup', [
            'egg' => $egg['id'],
            'image' => (string) $option('image', $sameEgg ? $container['image'] : $egg['docker_image']),
            'startup' => (string) $option('startup', $sameEgg ? $container['startup_command'] : $egg['startup']),
            'environment' => $this->environment($egg, $option, $sameEgg ? (array) $container['environment'] : []),
            'skip_scripts' => !empty($container['skip_scripts']),
        ]);
    }

    /** 修改面板密码。只能改确认属于该客户的账号。 */
    public function changePassword(string $serviceId, string $clientId, string $password): void
    {
        if ($password === '') {
            throw new \RuntimeException(Lang::get('error_password_empty'));
        }

        $user = $this->user((int) $this->requireServer($serviceId)['user']);
        if (!$this->isLinked($user, $clientId)) {
            throw new \RuntimeException(Lang::get('error_not_linked'));
        }

        $this->updateUser($user, ['password' => $password]);
    }

    /** 由管理员手动确认：把服务器所属的面板账号关联到该客户。 */
    public function linkClient(string $serviceId, string $clientId): void
    {
        $user = $this->user((int) $this->requireServer($serviceId)['user']);
        if (!empty($user['root_admin'])) {
            throw new \RuntimeException(Lang::get('error_link_admin'));
        }

        $external = (string) $user['external_id'];
        if ($external !== '' && $external !== $clientId) {
            throw new \RuntimeException(Lang::get('error_link_other', $external));
        }

        $this->updateUser($user, ['external_id' => $clientId]);
    }

    /** 免密登录地址，60 秒内有效，只能用一次。需要面板启用 billing-bridge 扩展。 */
    public function loginUrl(string $serviceId, string $clientId): string
    {
        try {
            return $this->api->post('extensions/billing-bridge/login', [
                'client_id' => $clientId,
                'service_id' => $serviceId,
            ])['url'];
        } catch (ApiException $e) {
            $messages = [
                'ClientNotLinked' => 'error_not_linked',
                'AdministratorLoginRefused' => 'error_not_linked',
                'ServerNotFound' => 'error_not_linked',
            ];
            if (isset($messages[$e->errorCode])) {
                throw new \RuntimeException(Lang::get($messages[$e->errorCode]));
            }
            if ($e->status === 404) {
                throw new \RuntimeException(Lang::get('error_no_bridge'));
            }

            throw $e;
        }
    }

    /** 该面板账号是否确认属于这个客户。管理员账号永远不算。 */
    public function isLinked(array $user, string $clientId): bool
    {
        return empty($user['root_admin']) && $clientId !== '' && (string) $user['external_id'] === $clientId;
    }

    /** @return array<int, string> 预设 ID => 名称 */
    public function eggs(): array
    {
        return $this->names('eggs', 'name');
    }

    /** @return array<int, string> 地域 ID => 名称 */
    public function locations(): array
    {
        return $this->names('locations', 'short');
    }

    public function testConnection(): void
    {
        if ($this->api->get('nodes?per_page=1')['data'] === []) {
            throw new \RuntimeException(Lang::get('error_no_nodes'));
        }
    }

    private function requireServer(string $serviceId): array
    {
        $server = $this->findServer($serviceId);
        if ($server === null) {
            throw new \RuntimeException(Lang::get('error_missing'));
        }

        return $server;
    }

    /**
     * 查找或创建客户的面板账号。
     *
     * 邮箱相同但没关联过的账号，只把服务器挂上去，不自动关联：计费系统的邮箱可能没验证过，不能证明是同一个人。
     */
    private function findOrCreateUser(array $client): array
    {
        $user = $this->api->find('users/external/' . rawurlencode($client['id']));
        if ($user !== null) {
            return $user['attributes'];
        }

        $existing = $this->findUserByEmail($client['email']);
        if ($existing !== null) {
            if ((string) $existing['external_id'] !== '') {
                throw new \RuntimeException(Lang::get('error_email_taken', $client['email']));
            }

            return $existing;
        }

        // 国内客户常常只填一个名字，而面板要求姓和名都不为空。
        $first = trim($client['first_name']);
        $last = trim($client['last_name']);
        $first = $first !== '' ? $first : ($last !== '' ? $last : 'User');

        return $this->api->post('users', [
            'external_id' => $client['id'],
            'email' => $client['email'],
            'username' => !empty($client['username']) ? $client['username'] : 'c' . $client['id'] . '_' . bin2hex(random_bytes(3)),
            'first_name' => $first,
            'last_name' => $last !== '' ? $last : $first,
        ])['attributes'];
    }

    private function findUserByEmail(string $email): ?array
    {
        $page = 1;
        do {
            // 面板的邮箱筛选是模糊匹配，必须逐个精确比对。
            $result = $this->api->get('users?per_page=100&page=' . $page . '&filter[email]=' . rawurlencode($email));
            foreach ($result['data'] as $user) {
                if (strcasecmp($user['attributes']['email'], $email) === 0) {
                    return $user['attributes'];
                }
            }
            $pages = isset($result['meta']['pagination']['total_pages']) ? (int) $result['meta']['pagination']['total_pages'] : 1;
        } while ($page++ < $pages);

        return null;
    }

    private function updateUser(array $user, array $changes): void
    {
        $this->api->patch('users/' . $user['id'], $changes + [
            'email' => $user['email'],
            'username' => $user['username'],
            'first_name' => $user['first_name'],
            'last_name' => $user['last_name'],
        ]);
    }

    private function egg(int $eggId): array
    {
        $egg = $this->api->find('eggs/' . $eggId . '?include=variables');
        if ($egg === null) {
            throw new \RuntimeException(Lang::get('error_egg', $eggId));
        }

        return $egg['attributes'];
    }

    private function environment(array $egg, callable $option, array $current): array
    {
        $environment = [];
        foreach ($egg['relationships']['variables']['data'] as $variable) {
            $attributes = $variable['attributes'];
            $name = $attributes['env_variable'];
            $fallback = isset($current[$name]) ? $current[$name] : $attributes['default_value'];
            $environment[$name] = $option($name, $option($attributes['name'], $fallback));
        }

        return $environment;
    }

    private function limits(callable $option): array
    {
        $limits = [
            'memory' => (int) $option('memory', 0),
            'swap' => (int) $option('swap', 0),
            'disk' => (int) $option('disk', 0),
            'io' => (int) $option('io', 500),
            'cpu' => (int) $option('cpu', 0),
        ];

        // 面板里 0 表示不限制。漏填时宁可开通失败，也不能送出一台无限资源的服务器。
        foreach (['memory', 'disk', 'cpu'] as $key) {
            if ((string) $option($key, '') === '') {
                throw new \RuntimeException(Lang::get('error_option_missing', Lang::get('option_' . $key)));
            }
        }

        $threads = trim((string) $option('threads', ''));
        if ($threads !== '') {
            $limits['threads'] = $threads;
        }

        return $limits;
    }

    private function featureLimits(callable $option): array
    {
        // 始终传数字：升降配接口把 null 当成不限制。
        return [
            'databases' => (int) $option('databases', 0),
            'allocations' => (int) $option('allocations', 0),
            'backups' => (int) $option('backups', 0),
        ];
    }

    private function requiredId(callable $option, string $key): int
    {
        $id = (int) $option($key, 0);
        if ($id < 1) {
            throw new \RuntimeException(Lang::get('error_option_missing', Lang::get('option_' . $key)));
        }

        return $id;
    }

    /** 主端口的连接地址，优先用节点设置的别名（域名）。 */
    private function address(array $server): string
    {
        foreach ($server['relationships']['allocations']['data'] as $allocation) {
            $attributes = $allocation['attributes'];
            if ((int) $attributes['id'] === (int) $server['allocation']) {
                return (!empty($attributes['alias']) ? $attributes['alias'] : $attributes['ip']) . ':' . $attributes['port'];
            }
        }

        return '';
    }

    private function names(string $endpoint, string $field): array
    {
        $names = [];
        $page = 1;
        do {
            $result = $this->api->get($endpoint . '?per_page=100&page=' . $page);
            foreach ($result['data'] as $item) {
                $names[$item['attributes']['id']] = $item['attributes'][$field] . ' (#' . $item['attributes']['id'] . ')';
            }
            $pages = isset($result['meta']['pagination']['total_pages']) ? (int) $result['meta']['pagination']['total_pages'] : 1;
        } while ($page++ < $pages);

        return $names;
    }

    /** @param mixed $value */
    private function enabled($value): bool
    {
        return in_array(strtolower((string) $value), ['1', 'on', 'yes', 'true'], true);
    }

    /**
     * @param mixed $value 逗号分隔，也接受中文逗号
     * @return list<string>
     */
    private function split($value): array
    {
        $parts = array_map('trim', explode(',', str_replace('，', ',', (string) $value)));

        return array_values(array_filter($parts, function ($part) {
            return $part !== '';
        }));
    }
}
