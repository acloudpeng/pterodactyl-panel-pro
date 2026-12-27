# Paper、Folia、Velocity 用 PaperMC 的接口，Purpur 用自己的接口。
FILL='https://fill.papermc.io/v3/projects'
PURPUR='https://api.purpurmc.org/v2/purpur'

official_versions() {
    if [ "$PROJECT" = purpur ]; then get "$PURPUR" | jq -r '.versions[]'
    else get "$FILL/$PROJECT" | jq -r '.versions[][]'; fi
}

# official 版本 构建：查询官方源，结果放在 OF_BUILD、OF_URL、OF_HASH
official() {
    OF_BUILD=; OF_URL=; OF_HASH=
    if [ "$PROJECT" = purpur ]; then
        info=$(get "$PURPUR/$1/$2") || return 1
        OF_BUILD=$(printf '%s' "$info" | jq -r '.build // empty')
        OF_HASH=$(printf '%s' "$info" | jq -r '.md5 // empty | "md5:" + .')
        OF_URL="$PURPUR/$1/$OF_BUILD/download"
    else
        info=$(get "$FILL/$PROJECT/versions/$1/builds/$2") || return 1
        OF_BUILD=$(printf '%s' "$info" | jq -r '.id // empty')
        OF_HASH=$(printf '%s' "$info" | jq -r '.downloads["server:default"].checksums.sha256 // empty | "sha256:" + .')
        OF_URL=$(printf '%s' "$info" | jq -r '.downloads["server:default"].url // empty')
    fi
    [ -n "$OF_BUILD" ] && [ -n "$OF_HASH" ] && [ -n "$OF_URL" ]
}

# lookup 构建：同时查镜像和官方源，留空查最新构建。构建号放在 number，查不到时是 latest
# 官方源的校验值最可信，所以查同一个构建；官方源连不上时用镜像自己的校验值。
lookup() {
    fastmirror "$CORE" "$VERSION" "${1:+build$1}"
    number=${FM_BUILD#build}
    case "$number" in ''|*[!0-9]*) number=latest ;; esac
    [ -n "$FM_URL" ] && RETRIES=0
    official "$VERSION" "$number"
    RETRIES=2
}

# Paper 系核心第一次启动时会去 Mojang 下载原版服务端，这里提前放好。
prepare_vanilla() {
    context=$(unzip -p "$1" META-INF/download-context 2>/dev/null)
    if [ -n "$context" ]; then
        hash=$(printf '%s' "$context" | cut -f1)
        url=$(printf '%s' "$context" | cut -f2)
        name=$(printf '%s' "$context" | cut -f3 | tr -d '\r\n')
    else
        settings=$(unzip -p "$1" patch.properties 2>/dev/null | tr -d '\r\\')
        hash=$(printf '%s\n' "$settings" | sed -n 's/^originalHash=//p')
        url=$(printf '%s\n' "$settings" | sed -n 's/^sourceUrl=//p')
        name="mojang_$(printf '%s\n' "$settings" | sed -n 's/^version=//p').jar"
    fi
    { [ -n "$url" ] && [ -n "$hash" ]; } || return 0
    verify "cache/$name" "sha256:$hash" && return 0
    say "正在准备原版服务端"
    mkdir -p cache
    download "cache/$name" "sha256:$hash" "$(mirrored "$url")" "sha256:$hash" "$url" || say "  没有下载成功，第一次启动时会再试"
}

VERSION=${MINECRAFT_VERSION:-latest}
BUILD=${BUILD_NUMBER:-latest}

if [ -n "${DL_PATH:-}" ]; then
    url=$(printf '%s' "$DL_PATH" | sed -e "s/{{MINECRAFT_VERSION}}/$VERSION/g" -e "s/{{BUILD_NUMBER}}/$BUILD/g")
    say "使用指定的下载地址"
    download "$WORK/server.jar" '' "$url" || fail "指定的下载地址无法下载，或文件不是有效的 jar：$url"
    TITLE="$TITLE（自定义下载地址）"
else
    if [ "$VERSION" = latest ]; then
        VERSION=$(get "$FASTMIRROR/api/v3/$CORE" | jq -r '.data.mc_versions[]' | releases | head -1)
        [ -n "$VERSION" ] || VERSION=$(official_versions | releases | head -1)
        [ -n "$VERSION" ] || fail "查询不到 $TITLE 的版本，国内镜像和官方源都连不上"
    fi

    case "$BUILD" in
        latest|'') BUILD= ;;
        *[!0-9]*) say "构建号 $BUILD 无效，使用最新构建"; BUILD= ;;
    esac
    lookup "$BUILD"
    # 查不到可能是网络刚好不通，再试一次。
    [ -z "$FM_URL$OF_URL" ] && [ -s /tmp/unreachable.txt ] && sleep 5 && lookup "$BUILD"
    if [ -n "$BUILD" ] && [ -z "$FM_URL$OF_URL" ]; then
        say "$VERSION 没有构建 $BUILD，使用最新构建"
        lookup ''
    fi
    if [ -z "$FM_URL$OF_URL" ]; then
        known=$(get "$FASTMIRROR/api/v3/$CORE" | jq -r '.data.mc_versions[]')
        [ -n "$known" ] || known=$(official_versions)
        [ -n "$known" ] || fail "查询不到 $TITLE $VERSION，国内镜像和官方源都连不上"
        fail "$TITLE 没有 $VERSION 这个版本。可以填 latest，或这些版本：$(printf '%s\n' "$known" | releases | head -40 | tr '\n' ' ')"
    fi

    [ -n "$FM_URL" ] || number=$OF_BUILD
    # 同一个构建用官方的校验值检查镜像；镜像落后于官方时，各自用各自的校验值。
    [ "$number" = "$OF_BUILD" ] && FM_HASH=$OF_HASH
    case "$number" in latest) TITLE="$TITLE $VERSION（最新构建）" ;; *) TITLE="$TITLE $VERSION（构建 $number）" ;; esac
    say "正在安装 $TITLE"
    download "$WORK/server.jar" "$FM_HASH" "$FM_URL" "$OF_HASH" "$OF_URL" ||
        fail "$TITLE 下载失败，国内镜像和官方源都试过了"
fi
