#!/usr/bin/env bash
# 构建开发镜像。Docker 守护进程没有代理时，构建步骤仍会使用当前 shell 的代理。
# 去掉 Dockerfile 首行的 syntax 声明，避免额外从 Docker Hub 拉取 BuildKit 前端。
set -euo pipefail
cd "$(dirname "$0")"
proxy=()
for v in http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY; do
  [ -n "${!v:-}" ] && proxy+=(--build-arg "$v=${!v}")
done
sed '1{/^# syntax=/d}' ../panel/Dockerfile | docker build --progress=plain "${proxy[@]}" -t pterodactyl-panel-pro:dev -f - ../panel > /tmp/build-panel.log 2>&1 &
panel=$!
docker build --progress=plain "${proxy[@]}" -t ptero-pro-dev-wings ./wings > /tmp/build-wings.log 2>&1 &
wings=$!
code=0
wait "$wings" || { echo "wings 构建失败"; tail -20 /tmp/build-wings.log; code=1; }
wait "$panel" || { echo "panel 构建失败"; tail -30 /tmp/build-panel.log; code=1; }
[ "$code" = 0 ] && docker image inspect pterodactyl-panel-pro:dev ptero-pro-dev-wings --format '{{index .RepoTags 0}} {{.Size}}'
exit "$code"
