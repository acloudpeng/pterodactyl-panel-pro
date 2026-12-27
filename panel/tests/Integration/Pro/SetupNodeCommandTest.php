<?php

declare(strict_types=1);

namespace Pterodactyl\Tests\Pest\Integration\Pro\SetupNodeCommandTest;

use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Http;
use Pterodactyl\Models\Allocation;
use Pterodactyl\Models\Location;
use Pterodactyl\Models\Node;
use Pterodactyl\Services\Daemon\DaemonConnection;
use Pterodactyl\Tests\Integration\IntegrationTestCase;
use Symfony\Component\Yaml\Yaml;

uses(IntegrationTestCase::class, DatabaseTransactions::class);

test('it registers this machine as a node behind the panel', function (): void {
    config()->set('app.url', 'https://panel.example.cn/');
    Allocation::query()->delete();
    Node::query()->delete();
    Location::query()->delete();

    $arguments = [
        '--memory' => '4096', '--disk' => '20480', '--ports' => '25565-25567,30000',
        '--panel' => 'http://panel', '--subnet' => '172.30.0.0/16', '--dns' => '223.5.5.5,119.29.29.29',
    ];

    expect(Artisan::call('pro:node', $arguments))->toBe(0);
    $configuration = Yaml::parse(Artisan::output());
    $node = Node::query()->sole();

    expect($configuration)->toMatchArray([
        'uuid' => $node->uuid,
        'token_id' => $node->daemon_token_id,
        'remote' => 'http://panel',
        'allowed_origins' => ['https://panel.example.cn'],
        'ignore_panel_config_updates' => true,
        'docker' => ['network' => [
            'dns' => ['223.5.5.5', '119.29.29.29'],
            'interface' => '172.30.0.1',
            'interfaces' => ['v4' => ['subnet' => '172.30.0.0/16', 'gateway' => '172.30.0.1']],
        ]],
    ])
        ->and($configuration['api']['port'])->toBe(8080)
        ->and($configuration['api']['ssl']['enabled'])->toBeFalse()
        ->and($node->getConnectionAddress())->toBe('https://panel.example.cn:443')
        ->and($node->name)->toBe('本机')
        ->and($node->location->long)->toBe('本机')
        ->and($node->allocations()->orderBy('port')->pluck('port')->all())->toBe([25565, 25566, 25567, 30000]);

    // 重复运行沿用同一个节点，密钥不变。
    expect(Artisan::call('pro:node', $arguments))->toBe(0)
        ->and(Yaml::parse(Artisan::output()))->toBe($configuration)
        ->and(Node::query()->count())->toBe(1)
        ->and(Allocation::query()->count())->toBe(4);
});

test('it reports invalid values', function (): void {
    config()->set('app.url', 'http://new.example.com:8000');

    expect(Artisan::call('pro:node', ['--memory' => 'much', '--disk' => '1']))->toBe(1)
        ->and(Node::query()->where('fqdn', 'new.example.com')->exists())->toBeFalse();
});

test('the panel reaches the node on its own machine through the internal address', function (?string $local, string $expected): void {
    Http::fake();
    config()->set('pro.local_node', ['fqdn' => $local, 'address' => 'http://wings:8080']);
    $node = Node::factory()->for(Location::factory())->create(['fqdn' => 'panel.example.cn', 'scheme' => 'https', 'daemonListen' => 443]);

    DaemonConnection::forNode($node)->request('GET', '/api/system');

    Http::assertSent(fn (Request $request): bool => $request->url() === $expected);
})->with([
    'local node' => ['panel.example.cn', 'http://wings:8080/api/system'],
    'another node' => ['other.example.cn', 'https://panel.example.cn/api/system'],
    'not configured' => [null, 'https://panel.example.cn/api/system'],
]);
