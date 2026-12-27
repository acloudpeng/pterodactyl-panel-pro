VERSION=${VANILLA_VERSION:-latest}
minecraft_versions || fail "查询不到 Minecraft 的版本列表，国内镜像和官方源都连不上"
case "$VERSION" in
    latest) VERSION=$(jq -r .latest.release /tmp/versions.json) ;;
    snapshot) VERSION=$(jq -r .latest.snapshot /tmp/versions.json) ;;
esac
jq -e --arg v "$VERSION" 'any(.versions[]; .id == $v)' /tmp/versions.json >/dev/null ||
    fail "Minecraft 没有 $VERSION 这个版本。可以填 latest、snapshot 或具体版本，例如 $(jq -r .latest.release /tmp/versions.json)"
minecraft_info "$VERSION" || fail "查询不到 Minecraft $VERSION 的下载信息"
jq -e .downloads.server /tmp/version.json >/dev/null || fail "Mojang 没有提供 $VERSION 的服务端"

say "正在安装原版 Minecraft $VERSION"
minecraft_file server "$WORK/server.jar" || fail "原版 Minecraft $VERSION 下载失败，国内镜像和官方源都试过了"
replace_jar "$WORK/server.jar"
finish "原版 Minecraft $VERSION"
