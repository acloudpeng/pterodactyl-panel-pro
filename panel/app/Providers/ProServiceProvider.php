<?php

declare(strict_types=1);

namespace Pterodactyl\Providers;

use Database\Seeders\EggSeeder;
use Database\Seeders\ProEggSeeder;
use Illuminate\Auth\Events\Authenticated;
use Illuminate\Contracts\Http\Kernel;
use Illuminate\Contracts\View\View;
use Illuminate\Mail\Events\MessageSending;
use Illuminate\Support\Facades\App;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\View as Views;
use Illuminate\Support\ServiceProvider;
use Laravel\Sanctum\Events\TokenAuthenticated;
use Pterodactyl\Models\User;
use Pterodactyl\Pro\MessageTranslator;
use Pterodactyl\Pro\MirroredServerConfiguration;
use Pterodactyl\Pro\MirroredServerInstall;
use Pterodactyl\Pro\TranslateResponses;
use Pterodactyl\Services\Servers\ServerConfigurationStructureService;
use Pterodactyl\Services\Servers\ServerInstallService;

/**
 * 翼龙面板pro 的入口。所有改动都从这里挂接，不修改官方代码，方便合并上游更新。
 */
final class ProServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(MessageTranslator::class);
        $this->app->bind(ServerConfigurationStructureService::class, MirroredServerConfiguration::class);
        $this->app->bind(ServerInstallService::class, MirroredServerInstall::class);
        $this->app->bind(EggSeeder::class, ProEggSeeder::class);
    }

    public function boot(Kernel $kernel): void
    {
        if (method_exists($kernel, 'pushMiddleware')) {
            $kernel->pushMiddleware(TranslateResponses::class);
        }

        // 官方只在网页请求里按用户切换语言，接口的报错始终用默认语言。
        Event::listen(Authenticated::class, fn (Authenticated $event) => $this->useLanguageOf($event->user));
        Event::listen(TokenAuthenticated::class, fn (TokenAuthenticated $event) => $this->useLanguageOf($event->token->tokenable ?? null));

        $this->translateMail();
    }

    private function useLanguageOf(mixed $user): void
    {
        if ($user instanceof User) {
            App::setLocale($user->language);
        }
    }

    private function translateMail(): void
    {
        $translate = fn (string $text): string => $this->app->make(MessageTranslator::class)->translate($text);

        Views::composer(['notifications::email', 'notifications::email-plain'], function (View $view) use ($translate): void {
            $data = $view->getData();
            foreach (['greeting', 'actionText', 'salutation'] as $name) {
                if (is_string($data[$name] ?? null)) {
                    $view->with($name, $translate($data[$name]));
                }
            }

            foreach (['introLines', 'outroLines'] as $name) {
                if (is_array($data[$name] ?? null)) {
                    $view->with($name, array_map(fn (mixed $line): mixed => is_string($line) ? $translate($line) : $line, $data[$name]));
                }
            }
        });

        Event::listen(MessageSending::class, function (MessageSending $event) use ($translate): void {
            $subject = $event->message->getSubject();
            if ($subject !== null) {
                $event->message->subject($translate($subject));
            }
        });
    }
}
