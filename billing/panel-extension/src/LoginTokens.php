<?php

declare(strict_types=1);

namespace BillingBridge;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Str;

/**
 * 一次性登录令牌。缓存里只保存令牌的哈希，60 秒后过期。
 */
final class LoginTokens
{
    public const int LIFETIME_SECONDS = 60;

    private const string PREFIX = 'billing-bridge:login:';

    public function issue(int $userId, string $path): string
    {
        $token = Str::random(64);
        Cache::put($this->key($token), ['user' => $userId, 'path' => $path], self::LIFETIME_SECONDS);

        return $token;
    }

    /**
     * @return array{user: int, path: string}|null 令牌不存在、已过期或已被使用时返回 null
     */
    public function consume(string $token): ?array
    {
        $key = $this->key($token);
        $login = Cache::get($key);

        // add() 是原子操作：同一个令牌的并发请求只有一个能成功。
        if (! is_array($login) || ! Cache::add($key.':used', true, self::LIFETIME_SECONDS * 2)) {
            return null;
        }

        Cache::forget($key);

        return $login;
    }

    private function key(string $token): string
    {
        return self::PREFIX.hash('sha256', $token);
    }
}
