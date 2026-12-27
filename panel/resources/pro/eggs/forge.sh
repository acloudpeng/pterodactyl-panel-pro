VERSION=$(printf '%s' "${MC_VERSION:-latest}" | tr -d ' ')
WANTED=$(printf '%s' "${LOADER_VERSION:-}" | tr -d ' ')
minecraft_versions || fail "查询不到 Minecraft 的版本列表，国内镜像和官方源都连不上"

# java_package Minecraft版本：安装器需要的 Java
java_package() {
    case "$1" in
        1.?|1.?.*|1.1[0-6]|1.1[0-6].*) echo openjdk8-jre-base ;;
        1.1[7-9]|1.1[7-9].*|1.20|1.20.[1-4]) echo openjdk17-jre-headless ;;
        1.*) echo openjdk21-jre-headless ;;
        *) echo openjdk25-jre-headless ;;
    esac
}

# forge_builds Minecraft版本：列出 Forge 版本，从新到旧，每行“版本 文件用的完整版本 校验值”
forge_builds() {
    get "$BMCLAPI/forge/minecraft/$1" | jq -r 'sort_by(-.build)[]
        | (.files[] | select(.category == "installer")) as $f
        | "\(.version) \(.mcversion)-\(.version)\(if .branch then "-" + .branch else "" end) sha1:\($f.hash)"' 2>/dev/null | grep . && return
    get 'https://maven.minecraftforge.net/net/minecraftforge/forge/maven-metadata.xml' |
        sed -n "s#.*<version>\($1-\([^<-]*\)[^<]*\)</version>.*#\2 \1 -#p"
}

# neoforge_builds Minecraft版本：同上，正式版排在测试版前面
neoforge_builds() {
    # NeoForge 的版本号去掉了 Minecraft 版本开头的“1.”，例如 1.21.1 对应 21.1.x，26.4 对应 26.4.0.x
    prefix=${1#1.}
    case "$1" in 1.*.*|[2-9]?.*.*) ;; *) prefix="$prefix.0" ;; esac
    { get "$BMCLAPI/neoforge/list/$1" | jq -r '.[].version' 2>/dev/null | grep . ||
        get 'https://maven.neoforged.net/api/maven/versions/releases/net/neoforged/neoforge' | jq -r '.versions[]'; } |
        jq -Rnr --arg p "$prefix." '[inputs | select(startswith($p))]
            | sort_by([(contains("-") | not), (split("-")[0] | split(".") | map(tonumber))]) | reverse[] | "\(.) \(.) -"'
}

[ "$KIND" = neoforge ] && builds=neoforge_builds || builds=forge_builds
case "$WANTED" in
    1.*-*|[2-9]?.*-[0-9]*) [ "$KIND" = forge ] && VERSION=${WANTED%%-*} && WANTED=${WANTED#*-} && WANTED=${WANTED%%-*} ;;
esac
if [ "$VERSION" = latest ] || [ -z "$VERSION" ]; then
    # 新的 Minecraft 刚发布时加载器还没跟上，所以往前找几个版本。
    for VERSION in $(jq -r '[.versions[] | select(.type == "release") | .id][:8][]' /tmp/versions.json); do
        $builds "$VERSION" > /tmp/builds.txt
        [ -s /tmp/builds.txt ] && break
    done
else
    $builds "$VERSION" > /tmp/builds.txt
fi
[ -s /tmp/builds.txt ] || fail "查询不到支持 Minecraft $VERSION 的 $TITLE，请确认版本号正确"
if [ -n "$WANTED" ]; then
    line=$(grep -F "$WANTED " /tmp/builds.txt | awk -v v="$WANTED" '$1 == v { print; exit }')
    [ -n "$line" ] || fail "Minecraft $VERSION 没有 $TITLE $WANTED。最近的版本：$(head -15 /tmp/builds.txt | cut -d' ' -f1 | tr '\n' ' ')"
else
    line=$(head -1 /tmp/builds.txt)
    if [ "$KIND" = forge ] && [ "${BUILD_TYPE:-recommended}" = recommended ]; then
        recommended=$(get "$BMCLAPI/forge/promos" | jq -r --arg n "$VERSION-recommended" '.[] | select(.name == $n) | .build.version // empty' 2>/dev/null)
        [ -n "$recommended" ] && line=$(awk -v v="$recommended" '$1 == v { print; exit }' /tmp/builds.txt | grep . || echo "$line")
    fi
fi
set -- $line
LOADER=$1; FULL=$2; HASH=$3
[ "$HASH" = - ] && HASH=
minecraft_info "$VERSION" || fail "查询不到 Minecraft $VERSION 的下载信息"

if [ "$KIND" = neoforge ]; then
    GROUP=net/neoforged/neoforge
    INSTALLER="https://maven.neoforged.net/releases/$GROUP/$FULL/neoforge-$FULL-installer.jar"
else
    GROUP=net/minecraftforge/forge
    INSTALLER="https://maven.minecraftforge.net/$GROUP/$FULL/forge-$FULL-installer.jar"
fi

say "正在安装 $TITLE $LOADER（Minecraft $VERSION）"
package=$(java_package "$VERSION")
say "正在准备安装工具（$package）"
packages "$package" zip || fail "无法下载安装器需要的 Java"
download "$WORK/installer.jar" "$HASH" "$(mirrored "$INSTALLER")" "$HASH" "$INSTALLER" || fail "$TITLE 安装器下载失败，国内镜像和官方源都试过了"

# 安装器只从国外下载依赖，所以按它的清单先从镜像下载好，它检查到文件已存在就会跳过。
unzip -p "$WORK/installer.jar" install_profile.json > /tmp/profile.json
if jq -e .versionInfo /tmp/profile.json >/dev/null 2>&1; then
    # 1.12 以前的旧格式
    jq -r "$MAVEN_PATH"' .versionInfo.libraries[] | select(.serverreq) | (.name | maven_path) as $p
        | "\(if .checksums then "sha1:" + .checksums[0] else "-" end) libraries/\($p) \(.url // "https://libraries.minecraft.net/")\($p)"' /tmp/profile.json > /tmp/libraries.txt
    vanilla="minecraft_server.$VERSION.jar"
else
    unzip -p "$WORK/installer.jar" "$(jq -r '.json // "/version.json" | ltrimstr("/")' /tmp/profile.json)" > /tmp/loader.json
    jq -r '.libraries[].downloads.artifact | select((.url // "") != "") | "sha1:\(.sha1) libraries/\(.path) \(.url)"' \
        /tmp/profile.json /tmp/loader.json | sort -u > /tmp/libraries.txt
    vanilla=$(jq -r --arg v "$VERSION" '.serverJarPath // "{ROOT}/minecraft_server.{MINECRAFT_VERSION}.jar"
        | gsub("\\{MINECRAFT_VERSION\\}"; $v) | gsub("\\{LIBRARY_DIR\\}"; "libraries") | gsub("\\{ROOT\\}/"; "")' /tmp/profile.json)
fi
rm -rf "libraries/$GROUP" unix_args.txt
offline=--offline
download_all /tmp/libraries.txt || { offline=; say "  有些依赖没有下载成功，由安装器再试"; }
minecraft_file server "$vanilla" || fail "原版 Minecraft $VERSION 下载失败，国内镜像和官方源都试过了"

# 1.17 到 1.21 的安装器还会去 Mojang 下载名称对照表，同样提前下载，并从安装步骤里去掉。
mappings=$(jq -r "$MAVEN_PATH"' select(any(.processors[]?; .args | index("DOWNLOAD_MOJMAPS")))
    | .data.MOJMAPS.server // empty | ltrimstr("[") | rtrimstr("]") | "libraries/" + maven_path' /tmp/profile.json)
if [ -n "$mappings" ]; then
    if minecraft_file server_mappings "$mappings"; then
        mkdir -p /tmp/patch
        jq 'del(.processors[] | select(.args | index("DOWNLOAD_MOJMAPS")))' /tmp/profile.json > /tmp/patch/install_profile.json
        (cd /tmp/patch && zip -q "$WORK/installer.jar" install_profile.json)
        zip -qd "$WORK/installer.jar" 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/*.DSA' >/dev/null 2>&1
    else
        offline=
    fi
fi

# installed：安装器生成了启动需要的文件，路径放在 STARTER
installed() {
    for STARTER in "libraries/$GROUP"/*/unix_args.txt "forge-$FULL-shim.jar" "forge-$FULL.jar" "forge-$FULL-universal.jar"; do
        [ -f "$STARTER" ] && return 0
    done
    return 1
}

# install_loader [--offline]：依赖都下载好时离线安装，免得安装器反复尝试连接国外网站
install_loader() { timeout 900 java -jar "$WORK/installer.jar" --installServer $1 > installer.log 2>&1 && installed; }

say "正在运行 $TITLE 安装器，需要一两分钟"
{ [ -n "$offline" ] && install_loader --offline; } || install_loader || {
    tail -20 installer.log
    fail "$TITLE 安装器运行失败，详细内容在 installer.log。如果提示内存不足，请调大节点的安装内存上限（installer_limits）"
}

# 新版用参数文件启动，旧版用 jar 启动，启动命令会自动选择。
case "$STARTER" in
    *unix_args.txt) ln -sf "$STARTER" unix_args.txt ;;
    *) replace_jar "$STARTER" ;;
esac
rm -f installer.log installer.jar.log run.bat
mkdir -p mods
finish "$TITLE $LOADER（Minecraft $VERSION）"
