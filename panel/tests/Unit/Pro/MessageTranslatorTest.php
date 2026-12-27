<?php

declare(strict_types=1);

namespace Pterodactyl\Tests\Pest\Unit\Pro\MessageTranslatorTest;

use Illuminate\Support\Facades\App;
use Pterodactyl\Pro\MessageTranslator;
use Pterodactyl\Tests\TestCase;

uses(TestCase::class);

test('messages are translated in Chinese', function (string $message, string $expected): void {
    App::setLocale('zh');

    expect((new MessageTranslator)->translate($message))->toBe($expected);
})->with([
    'exact' => ['You cannot delete your own account.', '您无法删除自己的账户。'],
    'placeholder' => ['Extension "votes" is not installed.', '扩展 "votes" 未安装。'],
    'two placeholders' => [
        'There was an error while communicating with the machine running this server. This error has been logged, please try again. (code: 502) (request_id: abc)',
        '与运行此服务器的机器通信时出错，错误已记录，请重试。（代码：502，请求 ID：abc）',
    ],
    'unknown' => ['Something nobody translated.', 'Something nobody translated.'],
]);

test('messages stay in English for English users', function (): void {
    App::setLocale('en');

    expect((new MessageTranslator)->translate('You cannot delete your own account.'))->toBe('You cannot delete your own account.');
});

test('translations only use placeholders their source has', function (string $file): void {
    /** @var array<string, string> $messages */
    $messages = json_decode((string) file_get_contents(resource_path("pro/{$file}.zh.json")), true, flags: JSON_THROW_ON_ERROR);

    foreach ($messages as $source => $translation) {
        $count = mb_substr_count($source, '{}');
        preg_match_all('/\{(\d+)\}/', $translation, $indexes);

        expect(mb_substr_count($translation, '{}'))->toBeLessThanOrEqual($count, $source);
        foreach ($indexes[1] as $index) {
            expect((int) $index)->toBeLessThan($count, $source);
        }
    }
})->with(['messages', 'egg-variables']);
