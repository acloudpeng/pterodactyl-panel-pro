VERSION=${MINECRAFT_VERSION:-latest}
minecraft_versions || fail "查询不到 Minecraft 的版本列表，国内镜像和官方源都连不上"
[ "$VERSION" = latest ] && VERSION=$(jq -r .latest.release /tmp/versions.json)

# fabric_meta 路径：先查镜像，再查官方源
fabric_meta() { get "$BMCLAPI/fabric-meta/v2/$1" || get "https://meta.fabricmc.net/v2/$1"; }

LOADER=${LOADER_VERSION:-latest}
if [ "$LOADER" = latest ]; then
    LOADER=$(fabric_meta "versions/loader/$VERSION" | jq -r '(map(select(.loader.stable)) + .)[0].loader.version // empty')
    [ -n "$LOADER" ] || fail "查询不到支持 Minecraft $VERSION 的 Fabric，请确认版本号正确（Fabric 支持 1.14 及以上）"
fi
fabric_meta "versions/loader/$VERSION/$LOADER/server/json" > /tmp/fabric.json
jq -e '.libraries[0]' /tmp/fabric.json >/dev/null 2>&1 || fail "没有适用于 Minecraft $VERSION 的 Fabric $LOADER"
minecraft_info "$VERSION" || fail "查询不到 Minecraft $VERSION 的下载信息"

say "正在安装 Fabric $LOADER（Minecraft $VERSION）"
packages zip || fail "无法下载打包工具"
jq -r "$MAVEN_PATH"' .libraries[] | (.name | maven_path) as $p
    | "\(if .sha1 then "sha1:" + .sha1 else "-" end) libraries/\($p) \(.url)\($p)"' /tmp/fabric.json > /tmp/libraries.txt
download_all /tmp/libraries.txt || fail "Fabric 的依赖没有下载完整，国内镜像和官方源都试过了"
VANILLA=".fabric/minecraft-$VERSION.jar"
minecraft_file server "$VANILLA" || fail "原版 Minecraft $VERSION 下载失败，国内镜像和官方源都试过了"

# 启动用的 jar 里只有一份依赖清单，和 Fabric 官方安装器生成的一样。清单每行不能超过 72 字节。
rm -rf /tmp/launcher
mkdir -p /tmp/launcher/META-INF
{
    echo 'Manifest-Version: 1.0'
    echo 'Main-Class: net.fabricmc.loader.launch.server.FabricServerLauncher'
    echo "Class-Path: $(cut -d' ' -f2 /tmp/libraries.txt | tr '\n' ' ' | sed 's/ $//')" | fold -b -w 70 | sed '2,$s/^/ /'
} > /tmp/launcher/META-INF/MANIFEST.MF
echo "launch.mainClass=$(jq -r .mainClass /tmp/fabric.json)" > /tmp/launcher/fabric-server-launch.properties
(cd /tmp/launcher && zip -qr "$WORK/server.jar" META-INF fabric-server-launch.properties) || fail "无法生成启动文件"
echo "serverJar=$VANILLA" > fabric-server-launcher.properties
mkdir -p mods
replace_jar "$WORK/server.jar"
finish "Fabric $LOADER（Minecraft $VERSION）"
