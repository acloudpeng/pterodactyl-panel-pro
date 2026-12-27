<?php

namespace PterodactylPro;

/** 面板接口返回的错误。message 可以直接显示给管理员。 */
class ApiException extends \RuntimeException
{
    /** @var int HTTP 状态码，0 表示没连上 */
    public $status;

    /** @var string 面板返回的错误代码 */
    public $errorCode;

    public function __construct(string $message, int $status = 0, string $errorCode = '')
    {
        parent::__construct($message);
        $this->status = $status;
        $this->errorCode = $errorCode;
    }
}
