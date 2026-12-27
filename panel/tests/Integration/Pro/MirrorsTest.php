<?php

declare(strict_types=1);

namespace Pterodactyl\Tests\Pest\Integration\Pro\MirrorsTest;

use Database\Seeders\EggSeeder;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Pterodactyl\Models\Egg;
use Pterodactyl\Tests\Integration\IntegrationTestCase;

uses(IntegrationTestCase::class, DatabaseTransactions::class);

const PRO_AUTHOR = 'eggs@pterodactyl-panel-pro.invalid';

test('Wings receives mirrored images while the panel keeps the original ones', function (): void {
    config()->set('pro.image_mirrors', ['ghcr.io' => 'ghcr.nju.edu.cn']);
    $server = $this->createServerModel(['image' => 'ghcr.io/pterodactyl/yolks:java_21']);
    $server->egg->update(['script_container' => 'ghcr.io/pterodactyl/installers:alpine']);

    $headers = ['Authorization' => 'Bearer '.$server->node->daemon_token_id.'.'.decrypt($server->node->daemon_token)];

    $this->getJson('/api/remote/servers/'.$server->uuid, $headers)
        ->assertOk()
        ->assertJsonPath('settings.container.image', 'ghcr.nju.edu.cn/pterodactyl/yolks:java_21');
    $this->getJson('/api/remote/servers/'.$server->uuid.'/install', $headers)
        ->assertOk()
        ->assertJsonPath('container_image', 'ghcr.nju.edu.cn/pterodactyl/installers:alpine');

    expect($server->refresh()->image)->toBe('ghcr.io/pterodactyl/yolks:java_21');
});

test('a new panel gets the mirrored Minecraft eggs instead of the official ones', function (): void {
    config()->set('pro.mirror_eggs', true);
    Egg::query()->delete();

    $this->seed(EggSeeder::class);

    expect(Egg::query()->where('author', PRO_AUTHOR)->pluck('name'))->toContain('Paper', 'Forge', '原版 Minecraft')
        ->and(Egg::query()->where('name', 'Paper')->count())->toBe(1)
        ->and(Egg::query()->where('name', 'Vanilla Minecraft')->exists())->toBeFalse()
        ->and(Egg::query()->where('name', 'Rust')->exists())->toBeTrue();
});

test('a panel migrated from the official one keeps and updates its official eggs', function (): void {
    config()->set('pro.mirror_eggs', true);
    Egg::query()->delete();
    $official = json_decode((string) file_get_contents(database_path('Seeders/eggs/minecraft/egg-paper.json')), true);
    $paper = Egg::factory()->create(['name' => $official['name'], 'author' => $official['author'], 'startup' => 'outdated']);

    $this->seed(EggSeeder::class);

    expect($paper->refresh()->startup)->toBe($official['startup'])
        ->and(Egg::query()->where('name', 'Paper')->where('author', PRO_AUTHOR)->exists())->toBeTrue();
});
