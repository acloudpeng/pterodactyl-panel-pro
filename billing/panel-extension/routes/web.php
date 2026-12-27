<?php

use BillingBridge\Http\ConsumeLoginController;
use Illuminate\Support\Facades\Route;

// GET /extensions/billing-bridge/login/{token}
// 公开路由：凭一次性令牌换取登录会话，所以要限流。
Route::get('/login/{token}', ConsumeLoginController::class)
    ->where('token', '[A-Za-z0-9]{64}')
    ->middleware('throttle:60,1')
    ->name('login');
