<?php

declare(strict_types=1);

namespace Pterodactyl\Pro;

use Closure;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** 翻译接口返回的报错信息、子用户权限说明和启动变量名称。 */
final readonly class TranslateResponses
{
    public function __construct(private MessageTranslator $translator) {}

    /**
     * @param  Closure(Request): Response  $next
     */
    public function handle(Request $request, Closure $next): Response
    {
        $response = $next($request);

        // api/remote 是 Wings 专用接口，内容会进入节点日志，保持英文便于排查。
        if (! $response instanceof JsonResponse || $request->is('api/remote/*')) {
            return $response;
        }

        $data = $response->getData(true);
        if (! is_array($data)) {
            return $response;
        }

        if (isset($data['errors']) && is_array($data['errors'])) {
            $data['errors'] = array_map(function (mixed $error): mixed {
                if (is_array($error) && is_string($error['detail'] ?? null)) {
                    $error['detail'] = $this->translator->translate($error['detail']);
                }

                return $error;
            }, $data['errors']);

            return $response->setData($data);
        }

        // 应用接口（api/application）保持原文：计费系统会按变量名匹配配置。
        $names = match (true) {
            $request->is('api/client/permissions') => null,
            $request->is('api/client/servers/*/startup', 'api/client/servers/*/startup/*') => ['name', 'description'],
            $request->is('api/admin/themes') => ['name', 'description'],
            default => [],
        };
        if ($names !== []) {
            array_walk_recursive($data, function (mixed &$value, int|string $key) use ($names): void {
                if (is_string($value) && ($names === null || in_array($key, $names, true))) {
                    $value = $this->translator->translate($value);
                }
            });

            return $response->setData($data);
        }

        return $response;
    }
}
