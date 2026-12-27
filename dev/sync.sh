#!/usr/bin/env bash
# 构建前端，并把前后端改动同步到运行中的开发面板，不重建镜像。
set -euo pipefail
cd "$(dirname "$0")/../panel"
rm -f public/assets/*.js public/assets/*.css public/assets/*.map
npx vite build >/tmp/vite.log 2>&1 || { tail -30 /tmp/vite.log; exit 1; }
panel=$(docker compose -f ../dev/compose.yaml ps -q panel)
tar -c app bootstrap/providers.php bootstrap/app.php config public/assets public/favicons resources/lang resources/pro resources/views routes | docker exec -i "$panel" tar -x -C /app
docker exec "$panel" sh -c 'cd /app && chown -R nginx:nginx bootstrap/cache && su-exec nginx php artisan optimize:clear >/dev/null && su-exec nginx sh .github/docker/optimize.sh >/dev/null && supervisorctl restart php-fpm >/dev/null 2>&1 || supervisorctl restart all >/dev/null'
