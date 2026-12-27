<?php

declare(strict_types=1);

namespace Pterodactyl\Pro;

use Pterodactyl\Models\Server;
use Pterodactyl\Services\Servers\EnvironmentService;
use Pterodactyl\Services\Servers\ServerConfigurationStructureService;

/** 下发给 Wings 的服务器配置，运行镜像换成国内镜像站的地址。 */
class MirroredServerConfiguration extends ServerConfigurationStructureService
{
    public function __construct(EnvironmentService $environment, private readonly ImageMirror $images)
    {
        parent::__construct($environment);
    }

    /** @return array<string, mixed> */
    public function forServer(Server $server): array
    {
        $configuration = parent::forServer($server);
        $configuration['container'] = [
            'image' => $this->images->rewrite($server->image),
            'requires_rebuild' => false,
        ];

        return $configuration;
    }
}
