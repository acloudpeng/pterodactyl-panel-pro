<?php

declare(strict_types=1);

namespace BillingBridge\Http;

use Pterodactyl\Http\Requests\Api\Application\ApplicationApiRequest;
use Pterodactyl\Services\Acl\Api\AdminAcl;

final class CreateLoginRequest extends ApplicationApiRequest
{
    // 能替用户登录等同于能改用户密码，所以要求同样的权限。
    protected ?string $resource = AdminAcl::RESOURCE_USERS;

    protected int $permission = AdminAcl::WRITE;

    /** @return array<string, list<string>> */
    public function rules(): array
    {
        return [
            'client_id' => ['required', 'string', 'max:191'],
            'service_id' => ['sometimes', 'nullable', 'string', 'max:191'],
        ];
    }
}
