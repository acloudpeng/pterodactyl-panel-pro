<?php

declare(strict_types=1);

namespace Pterodactyl\Tests\Pest\Unit\Pro\ImageMirrorTest;

use Illuminate\Config\Repository;
use Pterodactyl\Pro\ImageMirror;

test('it replaces the registry of an image', function (string $image, string $expected): void {
    $mirror = new ImageMirror(new Repository(['pro' => ['image_mirrors' => [
        'ghcr.io' => 'https://ghcr.nju.edu.cn/', 'quay.io' => '', 'docker.io' => 'mirror.example.com/hub',
    ]]]));

    expect($mirror->rewrite($image))->toBe($expected);
})->with([
    'mirrored registry' => ['ghcr.io/pterodactyl/yolks:java_21', 'ghcr.nju.edu.cn/pterodactyl/yolks:java_21'],
    'mirror with a path' => ['docker.io/library/redis:7', 'mirror.example.com/hub/library/redis:7'],
    'mirror left empty' => ['quay.io/a/b', 'quay.io/a/b'],
    'other registry' => ['registry.example.com/ghcr.io/a', 'registry.example.com/ghcr.io/a'],
    'no registry' => ['eclipse-temurin:8-jdk-jammy', 'eclipse-temurin:8-jdk-jammy'],
    'local image' => ['~ghcr.io/a/b', '~ghcr.io/a/b'],
]);
