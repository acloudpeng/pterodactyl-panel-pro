<?php

declare(strict_types=1);

namespace BillingBridge\Http;

use BillingBridge\LoginTokens;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Pterodactyl\Contracts\Users\CompletesLogins;
use Pterodactyl\Models\User;

/** 用一次性令牌登录，然后跳转到对应的服务器页面。 */
final class ConsumeLoginController
{
    public function __invoke(Request $request, string $token, LoginTokens $tokens, CompletesLogins $logins): RedirectResponse
    {
        $login = $tokens->consume($token);
        $user = $login === null ? null : User::query()->find($login['user']);

        // 签发之后用户可能被删除或升为管理员，这里再查一次。
        if ($login === null || $user === null || $user->root_admin) {
            return $this->redirect('/auth/login');
        }

        $current = $request->user();
        if ($current instanceof User && $current->id === $user->id) {
            return $this->redirect($login['path']);
        }

        if ($current !== null) {
            Auth::guard()->logout();
            $request->session()->invalidate();
        }

        // 开了两步验证的用户照常登录，不能因为来自计费系统就跳过验证。
        if ($user->use_totp) {
            return $this->redirect('/auth/login?'.http_build_query(['redirect' => $login['path']]));
        }

        $logins->complete($user);

        return $this->redirect($login['path']);
    }

    private function redirect(string $path): RedirectResponse
    {
        return new RedirectResponse($path, 302, [
            'Cache-Control' => 'no-store',
            'Referrer-Policy' => 'no-referrer',
        ]);
    }
}
