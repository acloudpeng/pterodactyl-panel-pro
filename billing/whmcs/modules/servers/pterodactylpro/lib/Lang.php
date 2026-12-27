<?php

namespace PterodactylPro;

class Lang
{
    /** @var array<string, string>|null */
    private static $strings;

    /** 加载语言。名称里包含 chinese 的一律用中文，其他用英文。 */
    public static function load(string $language): void
    {
        $file = stripos($language, 'chinese') !== false ? 'chinese' : 'english';
        self::$strings = require dirname(__DIR__) . '/lang/' . $file . '.php';
    }

    /** @param mixed ...$args */
    public static function get(string $key, ...$args): string
    {
        if (self::$strings === null) {
            self::load('chinese');
        }

        $text = isset(self::$strings[$key]) ? self::$strings[$key] : $key;

        return $args === [] ? $text : vsprintf($text, $args);
    }

    /** @return array<string, string> */
    public static function all(): array
    {
        self::get('');

        return (array) self::$strings;
    }
}
