<?php

declare(strict_types=1);

namespace Pterodactyl\Pro;

use Illuminate\Http\Request;
use Pterodactyl\Services\Servers\ServerInstallService;

/** 下发给 Wings 的安装信息，安装镜像换成国内镜像站的地址。 */
class MirroredServerInstall extends ServerInstallService
{
    public function __construct(private readonly ImageMirror $images) {}

    /** @return array{container_image: string|null, entrypoint: string|null, script: string|null} */
    public function info(Request $request, string $uuid): array
    {
        $info = parent::info($request, $uuid);
        $info['container_image'] = $info['container_image'] === null ? null : $this->images->rewrite($info['container_image']);

        return $info;
    }
}
