<?php

declare(strict_types=1);

namespace BillingBridge\Http;

use BillingBridge\LoginTokens;
use Illuminate\Http\JsonResponse;
use Pterodactyl\Models\Server;
use Pterodactyl\Models\User;

/**
 * 为计费系统的客户签发一次性登录地址。
 *
 * 只按 external_id 查找用户，绝不按邮箱：计费系统里的邮箱可能没验证过，
 * 按邮箱匹配会让人冒用他人邮箱登录对方的面板账号。
 */
final class CreateLoginController
{
    public function __invoke(CreateLoginRequest $request, LoginTokens $tokens): JsonResponse
    {
        $user = User::query()->where('external_id', $request->string('client_id')->toString())->first();
        if ($user === null) {
            return $this->error('ClientNotLinked', 404, 'No panel user is linked to this billing client.');
        }

        if ($user->root_admin) {
            return $this->error('AdministratorLoginRefused', 403, 'Administrators cannot sign in through the billing system.');
        }

        $path = '/';
        if ($request->filled('service_id')) {
            $server = Server::query()
                ->where('external_id', $request->string('service_id')->toString())
                ->where('owner_id', $user->id)
                ->first();

            if ($server === null) {
                return $this->error('ServerNotFound', 404, 'This billing client does not own a server for that service.');
            }

            $path = '/server/'.$server->uuidShort;
        }

        // 计费系统可能通过内网地址访问面板，所以不能用当前请求的主机名，要用面板的公开地址。
        $loginPath = route('extensions.billing-bridge.web.login', ['token' => $tokens->issue($user->id, $path)], absolute: false);

        return new JsonResponse([
            'url' => rtrim(config()->string('app.url'), '/').$loginPath,
            'expires_in' => LoginTokens::LIFETIME_SECONDS,
        ], 201);
    }

    private function error(string $code, int $status, string $detail): JsonResponse
    {
        return new JsonResponse(['errors' => [['code' => $code, 'status' => (string) $status, 'detail' => $detail]]], $status);
    }
}
