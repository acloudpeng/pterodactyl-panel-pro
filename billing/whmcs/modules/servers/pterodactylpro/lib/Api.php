<?php

namespace PterodactylPro;

/** 面板 Application API 客户端。不依赖任何计费系统。 */
class Api
{
    /** @var string */
    private $baseUrl;

    /** @var string */
    private $key;

    /** @var callable(string, string, string): void 参数依次为：动作、请求、响应 */
    private $log;

    public function __construct(string $baseUrl, string $key, callable $log)
    {
        $this->baseUrl = rtrim($baseUrl, '/');
        $this->key = trim($key);
        $this->log = $log;
    }

    public function baseUrl(): string
    {
        return $this->baseUrl;
    }

    public function get(string $endpoint): array
    {
        return $this->send('GET', $endpoint);
    }

    /** 与 get 相同，但资源不存在（404）时返回 null。 */
    public function find(string $endpoint): ?array
    {
        try {
            return $this->get($endpoint);
        } catch (ApiException $e) {
            // 只有面板自己的 404 才算“不存在”；地址填错得到的 404 网页必须报错，
            // 否则会被当成服务器已删除。
            if ($e->status === 404 && $e->errorCode !== '') {
                return null;
            }

            throw $e;
        }
    }

    public function post(string $endpoint, array $data = []): array
    {
        return $this->send('POST', $endpoint, $data);
    }

    public function patch(string $endpoint, array $data): array
    {
        return $this->send('PATCH', $endpoint, $data);
    }

    public function delete(string $endpoint): array
    {
        return $this->send('DELETE', $endpoint);
    }

    private function send(string $method, string $endpoint, ?array $data = null): array
    {
        $headers = ['Authorization: Bearer ' . $this->key, 'Accept: application/json'];
        $body = null;
        if ($data !== null) {
            $body = json_encode($data === [] ? new \stdClass() : $data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
            $headers[] = 'Content-Type: application/json';
        }

        $curl = curl_init($this->baseUrl . '/api/application/' . $endpoint);
        curl_setopt_array($curl, [
            CURLOPT_CUSTOMREQUEST => $method,
            CURLOPT_HTTPHEADER => $headers,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_USERAGENT => 'PterodactylPro-Billing/1.0',
            CURLOPT_CONNECTTIMEOUT => 10,
            // 建服、改配置时面板要等节点响应，不能太短。
            CURLOPT_TIMEOUT => 45,
            CURLOPT_SSLVERSION => CURL_SSLVERSION_TLSv1_2,
            CURLOPT_FOLLOWLOCATION => false,
        ]);
        if ($body !== null) {
            curl_setopt($curl, CURLOPT_POSTFIELDS, $body);
        }

        $raw = curl_exec($curl);
        $status = (int) curl_getinfo($curl, CURLINFO_HTTP_CODE);
        $error = curl_error($curl);
        curl_close($curl);

        ($this->log)($method . ' ' . $endpoint, (string) $body, $raw === false ? 'cURL: ' . $error : 'HTTP ' . $status . "\n" . $raw);

        if ($raw === false) {
            throw new ApiException(Lang::get('error_connect', $error));
        }

        if ($status >= 300 && $status < 400) {
            throw new ApiException(Lang::get('error_redirect'), $status);
        }

        $decoded = json_decode($raw, true);
        if ($status >= 200 && $status < 300) {
            if ($raw !== '' && !is_array($decoded)) {
                throw new ApiException(Lang::get('error_not_panel'), $status);
            }

            return (array) $decoded;
        }

        $errors = is_array($decoded) && isset($decoded['errors']) && is_array($decoded['errors']) ? $decoded['errors'] : [];
        $details = [];
        foreach ($errors as $item) {
            $field = isset($item['meta']['source_field']) ? $item['meta']['source_field'] . ': ' : '';
            $details[] = $field . (isset($item['detail']) ? $item['detail'] : '');
        }

        $hint = $status === 401 || $status === 403 ? Lang::get('error_forbidden') : '';
        throw new ApiException(
            trim(Lang::get('error_api', $status) . ' ' . implode(' ', $details) . ' ' . $hint),
            $status,
            isset($errors[0]['code']) ? (string) $errors[0]['code'] : ''
        );
    }
}
