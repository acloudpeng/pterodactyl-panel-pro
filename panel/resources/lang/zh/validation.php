<?php

declare(strict_types=1);

/**
 * Pterodactyl CHINA - Panel
 * 简体中文语言包，翻译与维护：Pterodactyl China
 * Copyright (c) 2018 - 2026 ValiantShishu <vlssu@vlssu.com>.
 *
 * This software is licensed under the terms of the MIT license.
 * https://opensource.org/licenses/MIT
 */

return [
    /*
    |--------------------------------------------------------------------------
    | Validation Language Lines
    |--------------------------------------------------------------------------
    |
    | The following language lines contain the default error messages used by
    | the validator class. Some of these rules have multiple versions such
    | as the size rules. Feel free to tweak each of these messages here.
    |
    */

    'accepted' => '您必须接受:attribute。',
    'active_url' => ':attribute不是有效的网址。',
    'after' => ':attribute必须晚于 :date。',
    'after_or_equal' => ':attribute必须等于或晚于 :date。',
    'alpha' => ':attribute只能由字母组成。',
    'alpha_dash' => ':attribute只能由字母、数字、短划线(-)和下划线(_)组成。',
    'alpha_num' => ':attribute只能由字母和数字组成。',
    'array' => ':attribute必须是一个数组。',
    'before' => ':attribute必须早于 :date。',
    'before_or_equal' => ':attribute必须等于或早于 :date。',
    'between' => [
        'numeric' => ':attribute必须在 :min 到 :max 之间。',
        'file' => ':attribute大小必须在 :min 到 :max KB 之间。',
        'string' => ':attribute长度必须在 :min 到 :max 个字符之间。',
        'array' => ':attribute必须包含 :min 到 :max 个元素。',
    ],
    'boolean' => ':attribute必须为布尔值。',
    'confirmed' => ':attribute两次输入不一致。',
    'date' => ':attribute不是一个有效的日期。',
    'date_format' => ':attribute的格式必须为 :format。',
    'different' => ':attribute和 :other 必须不同。',
    'digits' => ':attribute必须是 :digits 位数字。',
    'digits_between' => ':attribute必须是介于 :min 和 :max 位的数字。',
    'dimensions' => ':attribute的图片尺寸不符合要求。',
    'distinct' => ':attribute已经存在。',
    'email' => ':attribute必须是有效的电子邮箱地址。',
    'exists' => ':attribute不存在。',
    'file' => ':attribute必须是文件。',
    'filled' => ':attribute不能为空。',
    'image' => ':attribute必须是图片。',
    'in' => '所选的:attribute无效。',
    'in_array' => ':attribute在 :other 中不存在。',
    'integer' => ':attribute必须是整数。',
    'ip' => ':attribute必须是有效的 IP 地址。',
    'json' => ':attribute必须是正确的 JSON 格式。',
    'max' => [
        'numeric' => ':attribute不能大于 :max。',
        'file' => ':attribute大小不能超过 :max KB。',
        'string' => ':attribute长度不能超过 :max 个字符。',
        'array' => ':attribute最多只能包含 :max 个元素。',
    ],
    'mimes' => ':attribute必须是 :values 类型的文件。',
    'mimetypes' => ':attribute必须是 :values 类型的文件。',
    'min' => [
        'numeric' => ':attribute不能小于 :min。',
        'file' => ':attribute大小不能小于 :min KB。',
        'string' => ':attribute长度至少为 :min 个字符。',
        'array' => ':attribute至少包含 :min 个元素。',
    ],
    'not_in' => '所选的:attribute无效。',
    'numeric' => ':attribute必须是一个数字。',
    'present' => ':attribute必须存在。',
    'regex' => ':attribute格式不正确。',
    'required' => ':attribute不能为空。',
    'required_if' => '当 :other 为 :value 时:attribute不能为空。',
    'required_unless' => '当 :other 不为 :values 时:attribute不能为空。',
    'required_with' => '当 :values 存在时:attribute不能为空。',
    'required_with_all' => '当 :values 存在时:attribute不能为空。',
    'required_without' => '当 :values 不存在时:attribute不能为空。',
    'required_without_all' => '当 :values 都不存在时:attribute不能为空。',
    'same' => ':attribute和 :other 必须相同。',
    'size' => [
        'numeric' => ':attribute大小必须为 :size。',
        'file' => ':attribute大小必须为 :size KB。',
        'string' => ':attribute长度必须为 :size 个字符。',
        'array' => ':attribute必须包含 :size 个元素。',
    ],
    'string' => ':attribute必须是一个字符串。',
    'timezone' => ':attribute必须是有效的时区。',
    'unique' => ':attribute已经存在。',
    'uploaded' => ':attribute上传失败。',
    'url' => ':attribute格式不正确。',

    // 官方英文语言包没有写、由框架提供的规则
    'accepted_if' => '当 :other 为 :value 时必须接受:attribute。',
    'any_of' => ':attribute无效。',
    'ascii' => ':attribute只能包含英文字母、数字和符号。',
    'current_password' => '密码错误。',
    'date_equals' => ':attribute必须等于 :date。',
    'decimal' => ':attribute必须有 :decimal 位小数。',
    'declined' => '必须拒绝:attribute。',
    'doesnt_end_with' => ':attribute不能以下列内容结尾：:values。',
    'doesnt_start_with' => ':attribute不能以下列内容开头：:values。',
    'ends_with' => ':attribute必须以下列内容之一结尾：:values。',
    'enum' => '所选的:attribute无效。',
    'extensions' => ':attribute的扩展名必须是：:values。',
    'gt' => [
        'numeric' => ':attribute必须大于 :value。',
        'file' => ':attribute必须大于 :value KB。',
        'string' => ':attribute必须多于 :value 个字符。',
        'array' => ':attribute必须多于 :value 个元素。',
    ],
    'gte' => [
        'numeric' => ':attribute必须大于或等于 :value。',
        'file' => ':attribute必须大于或等于 :value KB。',
        'string' => ':attribute至少为 :value 个字符。',
        'array' => ':attribute至少包含 :value 个元素。',
    ],
    'hex_color' => ':attribute必须是有效的十六进制颜色。',
    'ipv4' => ':attribute必须是有效的 IPv4 地址。',
    'ipv6' => ':attribute必须是有效的 IPv6 地址。',
    'list' => ':attribute必须是列表。',
    'lowercase' => ':attribute只能使用小写字母。',
    'lt' => [
        'numeric' => ':attribute必须小于 :value。',
        'file' => ':attribute必须小于 :value KB。',
        'string' => ':attribute必须少于 :value 个字符。',
        'array' => ':attribute必须少于 :value 个元素。',
    ],
    'lte' => [
        'numeric' => ':attribute必须小于或等于 :value。',
        'file' => ':attribute必须小于或等于 :value KB。',
        'string' => ':attribute最多为 :value 个字符。',
        'array' => ':attribute最多包含 :value 个元素。',
    ],
    'max_digits' => ':attribute不能超过 :max 位数字。',
    'min_digits' => ':attribute至少为 :min 位数字。',
    'missing' => '不能提供:attribute。',
    'multiple_of' => ':attribute必须是 :value 的倍数。',
    'not_regex' => ':attribute格式不正确。',
    'password' => [
        'letters' => ':attribute至少要包含一个字母。',
        'mixed' => ':attribute至少要包含一个大写字母和一个小写字母。',
        'numbers' => ':attribute至少要包含一个数字。',
        'symbols' => ':attribute至少要包含一个符号。',
        'uncompromised' => '该:attribute曾出现在数据泄露中，请换一个。',
    ],
    'present_with' => '提供 :values 时必须同时提供:attribute。',
    'prohibited' => '不能提供:attribute。',
    'prohibited_if' => '当 :other 为 :value 时不能提供:attribute。',
    'prohibited_unless' => '只有当 :other 为 :values 时才能提供:attribute。',
    'required_array_keys' => ':attribute必须包含：:values。',
    'starts_with' => ':attribute必须以下列内容之一开头：:values。',
    'ulid' => ':attribute必须是有效的 ULID。',
    'uppercase' => ':attribute只能使用大写字母。',
    'uuid' => ':attribute必须是有效的 UUID。',

    /*
    |--------------------------------------------------------------------------
    | Custom Validation Attributes
    |--------------------------------------------------------------------------
    |
    | The following language lines are used to swap attribute place-holders
    | with something more reader friendly such as E-Mail Address instead
    | of "email". This simply helps us make messages a little cleaner.
    |
    */

    'attributes' => [
        'name' => '名称',
        'description' => '描述',
        'username' => '用户名',
        'user' => '用户名',
        'email' => '电子邮箱',
        'password' => '密码',
        'current_password' => '当前密码',
        'new_password' => '新密码',
        'password_confirmation' => '确认密码',
        'name_first' => '名字',
        'name_last' => '姓氏',
        'language' => '语言',
        'external_id' => '外部标识符',
        'memory' => '内存',
        'swap' => '交换分区',
        'disk' => '磁盘',
        'cpu' => 'CPU',
        'io' => 'IO 权重',
        'threads' => 'CPU 绑定',
        'startup' => '启动命令',
        'image' => 'Docker 镜像',
        'docker_image' => 'Docker 镜像',
        'egg' => '预设',
        'egg_id' => '预设',
        'owner_id' => '所有者',
        'node_id' => '节点',
        'location_id' => '地域',
        'allocation_id' => '端口',
        'database' => '数据库名称',
        'remote' => '允许连接来源',
        'fqdn' => '域名（FQDN）',
        'host' => '主机',
        'port' => '端口',
        'short' => '短代码',
        'long' => '描述',
        'source' => '源路径',
        'target' => '目标路径',
        'public_key' => '公钥',
        'allowed_ips' => '允许的 IP',
        'slug' => '标识',
        'color' => '颜色',
        'payload' => '任务内容',
        'time_offset' => '时间偏移',
        'code' => '验证码',
    ],

    // Internal validation logic for Pterodactyl
    'internal' => [
        'variable_value' => ':env 变量',
        'invalid_password' => '提供的密码对此账户无效。',
    ],
];
