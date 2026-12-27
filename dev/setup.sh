#!/usr/bin/env bash
# 初始化开发环境：管理员、节点、端口、API 密钥、对接扩展。可以重复运行。
set -euo pipefail
cd "$(dirname "$0")"
art() { docker compose exec -T panel su-exec nginx php artisan "$@"; }

art p:extension:install /billing/panel-extension --enable --replace --no-interaction | tail -2
docker compose exec -T panel su-exec nginx php artisan tinker --execute='
use Pterodactyl\Models\{User,Location,Node,Allocation,ApiKey};
if (! User::query()->where("username","admin")->exists()) {
    Artisan::call("p:user:make", ["--email"=>"admin@example.com","--username"=>"admin","--name-first"=>"Dev","--name-last"=>"Admin","--password"=>"dev-only-Passw0rd","--admin"=>1]);
}
if (! Location::query()->exists()) { Artisan::call("p:location:make", ["--short"=>"dev","--long"=>"Dev"]); }
if (! Node::query()->exists()) {
    Artisan::call("p:node:make", ["--name"=>"dev-node","--description"=>"","--locationId"=>Location::query()->value("id"),"--fqdn"=>"wings","--public"=>1,"--scheme"=>"http","--proxy"=>0,"--maintenance"=>0,"--maxMemory"=>16384,"--overallocateMemory"=>0,"--maxDisk"=>51200,"--overallocateDisk"=>0,"--uploadSize"=>100,"--daemonListeningPort"=>8080,"--daemonSFTPPort"=>2022,"--daemonBase"=>"/var/lib/pterodactyl/volumes"]);
    echo Artisan::output();
}
$node = Node::query()->first();
foreach (range(25565, 25604) as $port) {
    Allocation::query()->firstOrCreate(["node_id"=>$node->id,"ip"=>"0.0.0.0","port"=>$port], ["ip_alias"=>"play.example.com"]);
}
echo "nodes=".Node::query()->count()." allocations=".Allocation::query()->count()."\n";
'
docker compose exec -T panel su-exec nginx php artisan p:node:configuration 1 | docker compose exec -T wings sh -c 'cat > /etc/pterodactyl/config.yml.new && if ! cmp -s /etc/pterodactyl/config.yml.new /etc/pterodactyl/config.yml.src 2>/dev/null; then cp /etc/pterodactyl/config.yml.new /etc/pterodactyl/config.yml.src; mv /etc/pterodactyl/config.yml.new /etc/pterodactyl/config.yml; fi'
docker compose exec -T panel cat app/Models/ApiKey.php | grep -c class >/dev/null
