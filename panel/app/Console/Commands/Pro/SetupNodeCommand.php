<?php

declare(strict_types=1);

namespace Pterodactyl\Console\Commands\Pro;

use Illuminate\Console\Attributes\Description;
use Illuminate\Console\Attributes\Signature;
use Illuminate\Console\Command;
use Illuminate\Validation\ValidationException;
use Pterodactyl\Contracts\Allocations\CreatesAllocations;
use Pterodactyl\Contracts\Locations\CreatesLocations;
use Pterodactyl\Contracts\Nodes\CreatesNodes;
use Pterodactyl\Models\Location;
use Pterodactyl\Models\Node;
use Symfony\Component\Yaml\Yaml;

/**
 * 一键部署用：把面板所在的机器登记成节点，并输出 Wings 的配置。重复运行时沿用已有的节点。
 *
 * Wings 和面板共用一个域名和端口，由面板的 nginx 转发，所以不需要单独开放端口和申请证书。
 */
#[Description('把面板所在的机器登记成节点，并输出 Wings 配置（一键部署使用）')]
#[Signature('pro:node
                            {--name=本机 : 节点名称}
                            {--memory= : 可以分配的内存，单位 MiB}
                            {--disk= : 可以分配的磁盘，单位 MiB}
                            {--ports=25565-25600 : 分给游戏服务器的端口，多段用逗号分隔}
                            {--panel= : Wings 访问面板的内部地址，默认是面板网址}
                            {--subnet= : 游戏容器使用的网段，例如 172.30.0.0/16}
                            {--dns= : 游戏容器使用的 DNS，多个用逗号分隔}')]
final class SetupNodeCommand extends Command
{
    public function handle(CreatesLocations $locations, CreatesNodes $nodes, CreatesAllocations $allocations): int
    {
        $url = parse_url(config()->string('app.url'));
        $scheme = $url['scheme'] ?? 'http';
        $fqdn = $url['host'] ?? '';

        try {
            $node = Node::query()->where('fqdn', $fqdn)->first();
            if (! $node instanceof Node) {
                $location = Location::query()->first() ?? $locations->create(['short' => 'local', 'long' => '本机']);
                $node = $nodes->create([
                    'name' => $this->option('name'),
                    'description' => '',
                    'location_id' => $location->id,
                    'scheme' => $scheme,
                    'fqdn' => $fqdn,
                    'public' => true,
                    'behind_proxy' => true,
                    'maintenance_mode' => false,
                    'memory' => $this->option('memory'),
                    'memory_overallocate' => 0,
                    'disk' => $this->option('disk'),
                    'disk_overallocate' => 0,
                    'upload_size' => 100,
                    'daemon_listen' => $url['port'] ?? ($scheme === 'https' ? 443 : 80),
                    'daemon_sftp' => 2022,
                    'daemon_base' => '/var/lib/pterodactyl/volumes',
                ]);
            }

            if ($node->allocations()->doesntExist()) {
                $allocations->create($node, [
                    'allocation_ip' => '0.0.0.0',
                    'allocation_alias' => $fqdn,
                    'allocation_ports' => explode(',', (string) $this->option('ports')),
                ]);
            }
        } catch (ValidationException $validationException) {
            foreach ($validationException->validator->errors()->all() as $error) {
                $this->error($error);
            }

            return self::FAILURE;
        }

        $this->output->write(Yaml::dump($this->configuration($node->refresh()), 6, 2, Yaml::DUMP_EMPTY_ARRAY_AS_SEQUENCE));

        return self::SUCCESS;
    }

    /** @return array<string, mixed> */
    private function configuration(Node $node): array
    {
        $configuration = $node->getConfiguration();
        $configuration['api']['port'] = 8080;
        $configuration['remote'] = $this->option('panel') ?? $configuration['remote'];
        $configuration['allowed_origins'] = [mb_rtrim(config()->string('app.url'), '/')];
        // 面板里登记的是对外端口，和 Wings 实际监听的不同，不能让面板改回去。
        $configuration['ignore_panel_config_updates'] = true;

        $network = [];
        if (is_string($this->option('dns'))) {
            $network['dns'] = explode(',', $this->option('dns'));
        }

        if (is_string($this->option('subnet'))) {
            $gateway = preg_replace('#\.0/\d+$#', '.1', $this->option('subnet'));
            $network['interface'] = $gateway;
            $network['interfaces'] = ['v4' => ['subnet' => $this->option('subnet'), 'gateway' => $gateway]];
        }

        return $network === [] ? $configuration : [...$configuration, 'docker' => ['network' => $network]];
    }
}
