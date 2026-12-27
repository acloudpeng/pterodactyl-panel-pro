<?php

declare(strict_types=1);

namespace Pterodactyl\Tests\Pest\Integration\Pro\LocalizationTest;

use Pterodactyl\Contracts\Users\CreatesUsers;
use Pterodactyl\Models\User;
use Pterodactyl\Tests\Integration\IntegrationTestCase;

uses(IntegrationTestCase::class);

test('errors follow the language of the signed-in user', function (string $language, string $detail): void {
    $admin = User::factory()->create(['root_admin' => true, 'language' => $language]);

    $this->actingAs($admin)
        ->deleteJson('/api/admin/users/'.$admin->id)
        ->assertJsonPath('errors.0.detail', $detail);
})->with([
    'Chinese' => ['zh', '您不能删除自己的账户。'],
    'English' => ['en', 'You cannot delete your own account.'],
]);

test('validation messages name the field in Chinese', function (): void {
    $admin = User::factory()->create(['root_admin' => true, 'language' => 'zh']);

    $this->actingAs($admin)
        ->postJson('/api/admin/users', ['email' => 'not-an-email', 'username' => 'abc', 'name_first' => 'a', 'name_last' => 'b'])
        ->assertJsonPath('errors.0.detail', '电子邮箱必须是有效的电子邮箱地址。');
});

test('new users get the panel language', function (): void {
    config()->set('app.locale', 'zh');
    $user = $this->app->make(CreatesUsers::class)->create([
        'email' => 'zh-user@example.com', 'username' => 'zhuser', 'name_first' => '小明', 'name_last' => '王',
    ]);

    expect($user->language)->toBe('zh');
});

test('the fallback language loads together with the user language', function (): void {
    $this->getJson('/locales/locale.json?locale=zh+en&namespace=activity')
        ->assertOk()
        ->assertJsonPath('zh.activity.labels.actions.start', '启动')
        ->assertJsonStructure(['en' => ['activity']]);

    $this->getJson('/locales/locale.json?locale=zh+../en&namespace=activity')->assertUnprocessable();
});
