<?php

use BillingBridge\Http\CreateLoginController;
use Illuminate\Support\Facades\Route;
use Pterodactyl\Http\Middleware\Api\Application\AuthorizeExtensionApplicationRequest;

// POST /api/application/extensions/billing-bridge/login
//
// 面板默认要求调用扩展接口的密钥对所有资源都有写权限，因为它不知道扩展需要什么。
// 这个接口由 CreateLoginRequest 检查“用户：写入”权限，所以去掉默认检查，
// 避免计费系统里必须保存一把等同超级管理员的密钥。
Route::post('/login', CreateLoginController::class)
    ->withoutMiddleware(AuthorizeExtensionApplicationRequest::class)
    ->name('login');
