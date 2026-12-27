<?php

declare(strict_types=1);

namespace Pterodactyl\Pro;

use Illuminate\Support\Facades\App;
use Illuminate\Support\Facades\File;

/**
 * 翻译后端写死的英文提示（报错、权限说明、邮件内容）。
 *
 * 对照表是 resources/pro 下的 messages.zh.json 和 egg-variables.zh.json，键是英文原文，其中 {} 匹配任意内容，
 * 译文用 {} 按顺序取回，或用 {0}、{1} 按序号取回。没有对应译文时返回原文。
 */
final class MessageTranslator
{
    /** @var array<string, string>|null 不含占位符的原文 => 译文 */
    private ?array $exact = null;

    /** @var array<string, string> 正则 => 译文 */
    private array $patterns = [];

    public function translate(string $message): string
    {
        if (! str_starts_with(App::getLocale(), 'zh') || $message === '') {
            return $message;
        }

        $this->load();
        if (isset($this->exact[$message])) {
            return $this->exact[$message];
        }

        foreach ($this->patterns as $pattern => $translation) {
            if (preg_match($pattern, $message, $values) === 1) {
                $next = 0;

                return (string) preg_replace_callback(
                    '/\{(\d*)\}/',
                    function (array $match) use ($values, &$next): string {
                        $index = $match[1] === '' ? $next++ : (int) $match[1];

                        return $values[$index + 1] ?? '';
                    },
                    $translation,
                );
            }
        }

        return $message;
    }

    private function load(): void
    {
        if ($this->exact !== null) {
            return;
        }

        $this->exact = [];
        foreach (['messages', 'egg-variables'] as $file) {
            /** @var array<string, string> $messages */
            $messages = json_decode(File::get(resource_path("pro/{$file}.zh.json")), true, flags: JSON_THROW_ON_ERROR);
            foreach ($messages as $source => $translation) {
                if (! str_contains($source, '{}')) {
                    $this->exact[$source] = $translation;

                    continue;
                }

                $parts = array_map(fn (string $part): string => preg_quote($part, '/'), explode('{}', $source));
                $this->patterns['/^'.implode('(.*?)', $parts).'$/su'] = $translation;
            }
        }
    }
}
