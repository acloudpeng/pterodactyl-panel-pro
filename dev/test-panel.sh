#!/usr/bin/env bash
# 运行面板的后端测试和代码检查。可以加测试路径，只跑一部分：./test-panel.sh tests/Unit/Pro tests/Integration/Pro
set -euo pipefail
cd "$(dirname "$0")/../panel"
image=pterodactyl-panel-pro:dev
work=${XDG_CACHE_HOME:-$HOME/.cache}/ptero-pro-dev/panel-test
db=ptero-pro-test-db
network=ptero-pro-dev_default
shards=${SHARDS:-10}

mkdir -p "$work"
rsync -a --delete --exclude=/node_modules --exclude=/.git --exclude=/vendor --exclude=/public/assets --exclude=/storage/logs/ ./ "$work/"
cp "$work/.env.ci" "$work/.env"
if ! cmp -s composer.lock "$work/vendor/.lock"; then
  docker run --rm --entrypoint sh -e COMPOSER_ROOT_VERSION=2.0.0 -e COMPOSER_ALLOW_SUPERUSER=1 -e https_proxy="${https_proxy:-}" -e http_proxy="${http_proxy:-}" \
    -v "$work:/src" -w /src "$image" -c 'composer install -q --no-interaction --no-progress --no-scripts'
  cp composer.lock "$work/vendor/.lock"
fi

docker rm -f "$db" >/dev/null 2>&1 || true
docker run -d --rm --name "$db" --network "$network" --tmpfs /var/lib/mysql -e MARIADB_ROOT_PASSWORD=test-only mariadb:11.4 --innodb-flush-log-at-trx-commit=0 --max-connections=500 >/dev/null
out=$(mktemp -d)
trap 'docker rm -f "$db" >/dev/null 2>&1; rm -rf "$out"' EXIT
until docker exec "$db" mariadb -h127.0.0.1 -uroot -ptest-only -e 'SELECT 1' >/dev/null 2>&1; do sleep 1; done

# 每一片用自己的数据库和 storage 目录，互不影响。
run() {
  local name=$1; shift
  cp -r "$work/storage" "$out/storage-$name"
  docker exec "$db" mariadb -uroot -ptest-only -e "CREATE DATABASE testing_$name"
  docker run --rm --cpus 2 --entrypoint sh --network "$network" -v "$work:/src" -v "$out/storage-$name:/src/storage" -w /src \
    -e APP_ENV=testing -e APP_DEBUG=true -e DB_HOST="$db" -e DB_USERNAME=root -e DB_PASSWORD=test-only -e DB_DATABASE="testing_$name" \
    "$image" -c "php -d memory_limit=2G vendor/bin/pest --do-not-cache-result $*" >"$out/$name.log" 2>&1
}
check() {
  docker run --rm --entrypoint sh -v "$work:/src" -w /src "$image" -c "$2" >"$out/$1.log" 2>&1
}

names=()
pids=()
start() { names+=("$1"); "$2" "$@" & pids+=($!); }
go_run() { local name=$1; shift 2; run "$name" "$@"; }
go_check() { check "$1" "$3"; }
if [ $# -gt 0 ]; then
  start part go_run "$@"
else
  for i in $(seq "$shards"); do start "int$i" go_run "tests/Integration --shard=$i/$shards"; done
  for i in 1 2 3 4; do start "unit$i" go_run "tests/Unit --shard=$i/4"; done
fi
code=0
for i in "${!pids[@]}"; do
  if ! wait "${pids[$i]}"; then code=1; sed 's/\x1b\[[0-9;]*m//g' "$out/${names[$i]}.log" | grep -vE '^\s*$|^\s+✓' | { head -25; echo ...; tail -40; }; fi
done
if [ $# -eq 0 ]; then
  names2=(pint rector phpstan); pids2=()
  check pint 'vendor/bin/pint --test app config database routes tests' & pids2+=($!)
  check rector 'vendor/bin/rector process --dry-run --no-progress-bar app/Pro app/Providers database/Seeders tests/Unit/Pro tests/Integration/Pro' & pids2+=($!)
  check phpstan 'php -d memory_limit=4G vendor/bin/phpstan analyse --no-progress' & pids2+=($!)
  for i in 0 1 2; do
    if wait "${pids2[$i]}"; then echo "${names2[$i]} 通过"; else code=1; echo "${names2[$i]} 未通过"; tail -40 "$out/${names2[$i]}.log"; fi
  done
fi
sed 's/\x1b\[[0-9;]*m//g' "$out"/*.log | grep 'Tests:' | awk '{for(i=1;i<NF;i++){if($(i+1)~/^passed/)p+=$i;if($(i+1)~/^failed/)f+=$i;if($(i+1)~/^skipped/)s+=$i}}END{printf "合计：通过 %d，失败 %d，跳过 %d\n",p,f,s}'
exit $code
