<?php

declare(strict_types=1);

namespace Database\Seeders;

use Pterodactyl\Enum\EggSpecificTags;
use Pterodactyl\Models\Egg;

/**
 * 安装带国内镜像源的 Minecraft 预设，代替官方那几个从国外下载的预设。
 *
 * 从官方面板迁移过来时，已有的官方预设还在被服务器使用，所以保留并继续更新。
 */
class ProEggSeeder extends EggSeeder
{
    public function run(): void
    {
        if (! config()->boolean('pro.mirror_eggs')) {
            parent::run();

            return;
        }

        $directories = static::$import;
        if (! $this->hasOfficialMinecraftEggs()) {
            unset($directories['minecraft']);
        }

        foreach (['pro' => [EggSpecificTags::Minecraft], ...$directories] as $directory => $tags) {
            $this->parseEggFiles($directory, $tags);
        }
    }

    private function hasOfficialMinecraftEggs(): bool
    {
        foreach (glob(database_path('Seeders/eggs/minecraft/*.json')) ?: [] as $file) {
            $egg = json_decode((string) file_get_contents($file), true, 512, JSON_THROW_ON_ERROR);
            if (is_array($egg) && Egg::query()->where('author', $egg['author'])->where('name', $egg['name'])->exists()) {
                return true;
            }
        }

        return false;
    }
}
