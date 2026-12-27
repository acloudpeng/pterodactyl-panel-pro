# Arclight 第一次启动时会从它自带的国内镜像下载依赖，这里只需要下载主文件。
VERSION=${MINECRAFT_VERSION:-latest}
LOADER=${MOD_LOADER:-neoforge}

known=$(get "$FASTMIRROR/api/v3/Arclight" | jq -r '.data.mc_versions[]')
[ -n "$known" ] || fail "查询不到 Arclight 的版本，FastMirror 镜像连不上"
[ "$VERSION" = latest ] && VERSION=$(printf '%s\n' "$known" | sed -n "s/-$LOADER\$//p" | releases | head -1)
printf '%s\n' "$known" | grep -qxF "$VERSION-$LOADER" ||
    fail "Arclight 没有 $VERSION 的 $LOADER 版。可用版本：$(printf '%s\n' "$known" | tr '\n' ' ')"
fastmirror Arclight "$VERSION-$LOADER" || fail "查询不到 Arclight $VERSION-$LOADER 的下载信息"

say "正在安装 Arclight $FM_BUILD（Minecraft $VERSION，$LOADER）"
download "$WORK/server.jar" "$FM_HASH" "$FM_URL" || fail "Arclight 下载失败"
mkdir -p mods plugins
replace_jar "$WORK/server.jar"
finish "Arclight $FM_BUILD（Minecraft $VERSION，$LOADER）"
say "第一次启动会下载依赖并安装 $LOADER，需要几分钟。"
