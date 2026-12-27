VERSION=${BUNGEE_VERSION:-latest}
case "$VERSION" in latest|'') VERSION= ;; *[!0-9]*) say "构建号 $VERSION 无效，使用最新构建"; VERSION= ;; esac
fastmirror BungeeCord general "${VERSION:+build$VERSION}"
say "正在安装 BungeeCord（构建 ${VERSION:-最新}）"
download "$WORK/server.jar" "$FM_HASH" "$FM_URL" \
    '' "https://ci.md-5.net/job/BungeeCord/${VERSION:-lastStableBuild}/artifact/bootstrap/target/BungeeCord.jar" ||
    fail "BungeeCord 下载失败${VERSION:+，请确认构建 $VERSION 存在}"
replace_jar "$WORK/server.jar"
finish "BungeeCord"
