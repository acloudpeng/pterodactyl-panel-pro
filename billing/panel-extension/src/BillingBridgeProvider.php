<?php

declare(strict_types=1);

namespace BillingBridge;

use Pterodactyl\Extensions\ExtensionProvider;

final class BillingBridgeProvider extends ExtensionProvider
{
    public function boot(): void
    {
        $this->registerApiRoutes();
        $this->registerWebRoutes($this->extensionPath('routes', 'web.php'));
    }
}
