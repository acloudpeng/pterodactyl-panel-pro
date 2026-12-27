<?php

/** WHMCS 运行环境的最小替身：数据库、模块日志、语言。只用于测试。 */

namespace WHMCS\Database {
    class Capsule extends \Illuminate\Database\Capsule\Manager
    {
    }
}

namespace {
    error_reporting(E_ALL & ~E_DEPRECATED);
    set_error_handler(function ($level, $message, $file, $line) {
        // 依赖库在新版 PHP 上的弃用提示不算问题；模块自身的任何警告都算失败。
        if (strpos($file, '/vendor/') !== false || !(error_reporting() & $level)) {
            return false;
        }
        throw new ErrorException($message, 0, $level, $file, $line);
    });

    define('WHMCS', true);
    $_SESSION = ['Language' => 'chinese'];
    $GLOBALS['moduleLog'] = [];

    function logModuleCall($module, $action, $request, $response, $data = '', $mask = [])
    {
        // 与 WHMCS 一样，把 $mask 里的内容替换成星号后再保存。
        $GLOBALS['moduleLog'][] = str_replace($mask, '***', $module . '|' . $action . '|' . print_r($request, true) . '|' . print_r($response, true));
    }

    $capsule = new WHMCS\Database\Capsule();
    $capsule->addConnection(['driver' => 'sqlite', 'database' => ':memory:']);
    $capsule->setAsGlobal();
    WHMCS\Database\Capsule::schema()->create('tblhosting', function ($table) {
        $table->integer('id')->primary();
        $table->integer('userid');
        $table->string('username')->default('whmcsgen');
        $table->string('password')->default('whmcsgen');
        $table->string('dedicatedip')->default('');
    });
    WHMCS\Database\Capsule::schema()->create('tbladmins', function ($table) {
        $table->integer('id')->primary();
        $table->string('language');
    });
    WHMCS\Database\Capsule::schema()->create('tblconfiguration', function ($table) {
        $table->string('setting');
        $table->string('value');
    });
}
