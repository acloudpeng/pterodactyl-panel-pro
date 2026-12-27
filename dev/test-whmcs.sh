#!/usr/bin/env bash
# 在 PHP 7.4 和 8.3 上并行测试 WHMCS 模块。先运行 docker compose up -d 和 ./setup.sh。
set -euo pipefail
cd "$(dirname "$0")"
module=$(cd ../billing/whmcs && pwd)
cache=${XDG_CACHE_HOME:-$HOME/.cache}/ptero-pro-dev/whmcs
mkdir -p "$cache"

if [ ! -f "$cache/vendor/autoload.php" ] || ! cmp -s "$module/tests/composer.json" "$cache/composer.json"; then
  rm -f "$cache/composer.lock"
  cp "$module/tests/composer.json" "$cache/"
  docker run --rm -e https_proxy="${https_proxy:-}" -e http_proxy="${http_proxy:-}" -v "$cache:/app" composer:2 update -q --no-interaction --ignore-platform-reqs
fi

keys=$(docker compose exec -T panel su-exec nginx php artisan tinker --execute='
use Pterodactyl\Models\{ApiKey,User}; use Illuminate\Support\Str;
$admin = User::query()->where("username","admin")->firstOrFail();
ApiKey::query()->where("memo","whmcs-test")->delete();
$make = function (int $users) use ($admin) {
    $key = new ApiKey; $secret = Str::random(ApiKey::KEY_LENGTH); $id = ApiKey::generateTokenIdentifier(ApiKey::TYPE_APPLICATION);
    $key->forceFill(["user_id"=>$admin->id,"key_type"=>ApiKey::TYPE_APPLICATION,"identifier"=>$id,"token"=>encrypt($secret),"memo"=>"whmcs-test","allowed_ips"=>[],
        "r_servers"=>3,"r_users"=>$users,"r_eggs"=>1,"r_locations"=>1,"r_nodes"=>1,"r_allocations"=>1])->save();
    return $id.$secret;
};
echo "KEYS ".$make(3)." ".$make(1)."\n";' | grep '^KEYS ')
read -r _ key readonly_key <<<"$keys"

run() {
  docker run --rm --network ptero-pro-dev_default -v "$module:/module:ro" -v "$cache/vendor:/vendor:ro" \
    -e VENDOR_DIR=/vendor -e PANEL_HOST=panel -e PANEL_KEY="$key" -e PANEL_KEY_READONLY="$readonly_key" \
    -e EGG_NAME="${EGG_NAME:-原版 Minecraft}" -e ADMIN_EMAIL=admin@example.com "php:$1-cli-alpine" \
    sh -c 'find /module/modules -name "*.php" -exec php -l {} \; | grep -v "^No syntax errors" ; php /module/tests/integration.php'
}
out=$(mktemp -d)
run 7.4 >"$out/7.4" 2>&1 & a=$!
run 8.3 >"$out/8.3" 2>&1 & b=$!
code=0
wait $a || code=1
wait $b || code=1
cat "$out/7.4" "$out/8.3"; rm -rf "$out"
exit $code
