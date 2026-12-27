<?php

declare(strict_types=1);

namespace Pterodactyl\Pro;

use Illuminate\Contracts\Config\Repository;

/**
 * 把容器镜像地址换成国内镜像站，例如 ghcr.io/pterodactyl/yolks:java_21 换成
 * ghcr.nju.edu.cn/pterodactyl/yolks:java_21。
 *
 * 只在下发给 Wings 时替换，数据库和界面里仍是原来的地址，所以所有预设（包括自己导入的）
 * 都能用上，换镜像站也不用逐个修改。
 */
final readonly class ImageMirror
{
    public function __construct(private Repository $config) {}

    public function rewrite(string $image): string
    {
        [$registry, $path] = array_pad(explode('/', $image, 2), 2, null);
        $mirror = $path === null ? null : $this->mirrors()[$registry] ?? null;

        return $mirror === null ? $image : $mirror.'/'.$path;
    }

    /** @return array<string, string> */
    private function mirrors(): array
    {
        $mirrors = [];
        foreach ($this->config->array('pro.image_mirrors', []) as $registry => $mirror) {
            if (is_string($mirror) && mb_trim($mirror) !== '') {
                $mirrors[(string) $registry] = preg_replace('#^https?://|/+$#', '', mb_trim($mirror)) ?? '';
            }
        }

        return array_filter($mirrors);
    }
}
