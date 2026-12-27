<?php

declare(strict_types=1);

namespace Pterodactyl\Pro;

use Pterodactyl\Models\Node;

/** 和面板在同一台机器上的节点，见 config/pro.php。 */
final class LocalNode
{
    /** 面板连接这个节点用的内部地址。其他节点返回 null。 */
    public static function address(Node $node): ?string
    {
        $fqdn = config('pro.local_node.fqdn');

        return is_string($fqdn) && $fqdn !== '' && $fqdn === $node->fqdn
            ? config()->string('pro.local_node.address')
            : null;
    }
}
