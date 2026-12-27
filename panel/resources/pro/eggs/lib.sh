FASTMIRROR='https://download.fastmirror.net'
BMCLAPI='https://bmclapi2.bangbang93.com'
UA='pterodactyl-panel-pro'
REPORT='安装失败.txt'

# say 每行...
say() { printf '%s\n' "$@"; }

# Wings 不检查安装脚本的退出码，失败也会显示“安装完成”，所以把原因留在服务器文件里。
fail() {
    say "" "安装失败：$*"
    {
        say "安装失败：$*" ""
        say "时间：$(date '+%Y-%m-%d %H:%M:%S')"
        say "处理后请在面板的“设置”里重新安装服务器。安装成功后这个文件会自动删除。"
    } > "$REPORT"
    exit 1
}

# get 网址：读取版本信息
# 先存成文件再输出：直接输出的话，中途断开重试会把两次的内容拼在一起。
RETRIES=2
get() {
    host=$(printf '%s' "$1" | cut -d/ -f3)
    # 刚才连不上的网站只快速试一次，免得每次都等到超时。
    if grep -qxF "$host" /tmp/unreachable.txt 2>/dev/null; then limits='--connect-timeout 3 --max-time 10'
    else limits="--connect-timeout 6 --max-time 20 --retry $RETRIES --retry-delay 1 --retry-all-errors"; fi
    curl -fsSL -A "$UA" $limits -o /tmp/get.txt "$1" 2>/dev/null
    code=$?
    # 镜像限流或出错时可能返回一个网页，要当作失败，才会换官方源。
    case "$1" in *.xml) ;; *) [ $code = 0 ] && ! jq -e . /tmp/get.txt >/dev/null 2>&1 && code=1 ;; esac
    [ $code = 0 ] && cat /tmp/get.txt
    case $code in 6|7|28|35) echo "$host" >> /tmp/unreachable.txt ;; esac
    rm -f /tmp/get.txt
    return $code
}

# get_any 网址...：依次尝试，都失败时等几秒再试，共三轮。用于没有它就装不下去的信息
get_any() {
    for round in 1 2 3; do
        for candidate in "$@"; do get "$candidate" && return 0; done
        [ "$round" = 3 ] || sleep 5
    done
    return 1
}

# mirrored 官方网址：换成 BMCLAPI 上的同一个文件，没有镜像时原样返回
mirrored() {
    printf '%s\n' "$1" | sed -E \
        -e "s#^https?://(piston-data|piston-meta|launcher|launchermeta)\.mojang\.com/#$BMCLAPI/#" \
        -e "s#^https?://libraries\.minecraft\.net/#$BMCLAPI/maven/#" \
        -e "s#^https?://(maven\.minecraftforge\.net|files\.minecraftforge\.net/maven|maven\.neoforged\.net/releases|maven\.fabricmc\.net)/#$BMCLAPI/maven/#"
}

# verify 文件 校验值：校验值写成 sha1:xxx、sha256:xxx 或 md5:xxx；没有校验值时检查压缩包是否完整
verify() {
    [ -s "$1" ] || return 1
    case "$2" in
        sha1:?*|sha256:?*|md5:?*)
            [ "$("${2%%:*}sum" "$1" | cut -d' ' -f1)" = "$(printf '%s' "${2#*:}" | tr 'A-F' 'a-f')" ] ;;
        *) unzip -t "$1" >/dev/null 2>&1 ;;
    esac
}

# download 保存为 校验值 网址 [校验值 网址]...：依次尝试每个来源，中断后从断点继续
# 每一轮放宽能接受的最低速度：先避开慢的来源，都慢时也能下完。
download() {
    out=$1; shift
    part_hash=
    rm -f "$out.part"
    for floor in 204800 20480 512; do
        tried=0
        while [ $tried -lt $# ]; do
            want=$1; url=$2; shift 2; set -- "$@" "$want" "$url"
            tried=$((tried + 2))
            [ -n "$url" ] || continue
            # 只有确定是同一个文件时才能接着下载。
            { [ -n "$want" ] && [ "$want" = "$part_hash" ]; } || rm -f "$out.part"
            part_hash=$want
            host=$(printf '%s' "$url" | cut -d/ -f3)
            say "  正在从 $host 下载 ${out##*/}"
            curl -fsSL -A "$UA" --connect-timeout 10 --speed-limit "$floor" --speed-time 15 -C - -o "$out.part" "$url" 2>/dev/null
            case $? in
                0)
                    if verify "$out.part" "$want"; then
                        mv -f "$out.part" "$out"
                        say "  下载完成（$(du -h "$out" | cut -f1)）"
                        return 0
                    fi
                    say "  文件校验不通过，重新下载"
                    rm -f "$out.part" ;;
                18|28|56) say "  $host 太慢或连接中断，换一个来源" ;;
                *) say "  $host 下载失败，换一个来源"; rm -f "$out.part" ;;
            esac
        done
    done
    rm -f "$out.part"
    return 1
}

# releases：从标准输入的版本号里选出正式版，从新到旧排列
releases() {
    jq -Rnr '[inputs | select(test("^[0-9]+(\\.[0-9]+)*$"))] | sort_by(split(".") | map(tonumber)) | reverse[]'
}

# fastmirror 核心 版本 [构建]：查询 FastMirror，结果放在 FM_BUILD、FM_URL、FM_HASH
fastmirror() {
    FM_BUILD=${3:-}; FM_URL=; FM_HASH=
    if [ -z "$FM_BUILD" ]; then
        FM_BUILD=$(get "$FASTMIRROR/api/v3/$1/$2" | jq -r '.data.builds[0].core_version // empty')
        [ -n "$FM_BUILD" ] || return 1
    fi
    info=$(get "$FASTMIRROR/api/v3/$1/$2/$FM_BUILD") || return 1
    FM_URL=$(printf '%s' "$info" | jq -r '.data.download_url // empty')
    FM_HASH=$(printf '%s' "$info" | jq -r '.data.sha1 // empty | "sha1:" + .')
    [ -n "$FM_URL" ] && [ -n "$FM_HASH" ]
}

# minecraft_versions：Mojang 的版本列表
minecraft_versions() {
    [ -s /tmp/versions.json ] || get_any "$BMCLAPI/mc/game/version_manifest_v2.json" \
        'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json' > /tmp/versions.json
}

# minecraft_info 版本：保存这个版本的文件清单到 /tmp/version.json
minecraft_info() {
    minecraft_versions || return 1
    meta=$(jq -r --arg v "$1" '.versions[] | select(.id == $v) | .url' /tmp/versions.json)
    [ -n "$meta" ] || return 1
    get_any "$(mirrored "$meta")" "$meta" > /tmp/version.json
}

# minecraft_file 条目 保存为：下载 Mojang 发布的文件，条目是 server 或 server_mappings
minecraft_file() {
    url=$(jq -r --arg k "$1" '.downloads[$k].url // empty' /tmp/version.json)
    hash=$(jq -r --arg k "$1" '.downloads[$k].sha1 // empty' /tmp/version.json)
    [ -n "$url" ] || return 1
    verify "$2" "sha1:$hash" && return 0
    mkdir -p "$(dirname "$2")"
    download "$2" "sha1:$hash" "$(mirrored "$url")" "sha1:$hash" "$url"
}

# download_all 清单：下载清单里的文件，每行是“校验值 保存路径 官方网址”
# 镜像是公益服务，并发太高会被限制，所以最多同时下载 4 个。
download_all() {
    for pass in 镜像 阿里云镜像 镜像 官方源 镜像 官方源 检查; do
        : > /tmp/download.cfg
        missing=0
        while read -r hash path url; do
            verify "$path" "$hash" && continue
            missing=$((missing + 1))
            rm -f "$path"
            case "$pass" in
                镜像) url=$(mirrored "$url") ;;
                阿里云镜像) url="https://maven.aliyun.com/repository/public/${path#libraries/}" ;;
            esac
            printf 'url = "%s"\noutput = "%s"\n' "$url" "$path" >> /tmp/download.cfg
        done < "$1"
        [ "$missing" = 0 ] && return 0
        [ "$pass" = 检查 ] && return 1
        say "  正在从$pass下载 $missing 个依赖"
        curl -fsSL -A "$UA" --create-dirs --connect-timeout 10 --speed-limit 1024 --speed-time 20 \
            --retry 2 --parallel --parallel-max 4 -K /tmp/download.cfg 2>/dev/null
    done
}

# jq 函数：把 Maven 坐标 a.b:c:1.0:x@zip 变成路径 a/b/c/1.0/c-1.0-x.zip
MAVEN_PATH='def maven_path: split("@") as $e | ($e[0] | split(":")) as $p
    | ($p[0] | gsub("\\."; "/")) + "/" + $p[1] + "/" + $p[2] + "/" + $p[1] + "-" + $p[2]
    + (if $p[3] then "-" + $p[3] else "" end) + "." + ($e[1] // "jar");'

# packages 名称...：在安装容器里装软件包
packages() {
    for mirror in mirrors.aliyun.com mirrors.tuna.tsinghua.edu.cn dl-cdn.alpinelinux.org; do
        sed -i -E "s#https?://[^/]+/alpine#https://$mirror/alpine#" /etc/apk/repositories
        curl -fsI --connect-timeout 6 --max-time 10 "https://$mirror/alpine/" >/dev/null 2>&1 &&
            timeout 180 apk add -q --no-cache "$@" >/dev/null 2>&1 && return 0
        say "  $mirror 不可用，换一个来源"
    done
    return 1
}

# replace_jar 新文件：换上新的服务端文件，旧的保留为 .old
replace_jar() {
    [ -f "$SERVER_JARFILE" ] && mv -f "$SERVER_JARFILE" "$SERVER_JARFILE.old"
    mv -f "$1" "$SERVER_JARFILE"
}

finish() {
    rm -f "$REPORT"
    say "" "安装完成：$*"
}

mkdir -p /mnt/server
cd /mnt/server || exit 1

# 安装容器的 /tmp 只有 100 MB，大文件要放在服务器目录里。
WORK=/mnt/server/.install
rm -rf "$WORK"
mkdir -p "$WORK"
trap 'rm -rf "$WORK"' EXIT
SERVER_JARFILE=${SERVER_JARFILE:-server.jar}
