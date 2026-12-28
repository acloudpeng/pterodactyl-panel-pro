#!/usr/bin/env bash
# 用假的 docker 命令测试安装脚本：拉取镜像时的重试和换源，以及更新时换成新脚本。不访问网络，也不需要 root。
set -Eeuo pipefail
install=$(cd "$(dirname "$0")/.." && pwd)/deploy/install.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"

# 每次 docker pull 从 replies 取一行作为结果：ok、timeout（20 分钟没下完），其他内容当作报错。
cat >"$work/bin/docker" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$WORK/calls"
case "$*" in
  *mariadb-dump*) echo "-- Dump completed"; exit ;;
  "run "*" cat "*) exec cat "$WORK/image-script" ;;
esac
[ "$1" = pull ] || exit 0
reply=$(head -n 1 "$WORK/replies"); sed -i 1d "$WORK/replies"
case "$reply" in
  ok) echo "Status: Downloaded newer image" ;;
  timeout) exit 124 ;;
  *) echo "Error response from daemon: $reply" >&2; exit 1 ;;
esac
EOF
echo 'echo 200' >"$work/bin/curl"
echo 'echo 0' >"$work/bin/id"
chmod +x "$work"/bin/*

cat >"$work/run.sh" <<'EOF'
#!/usr/bin/env bash
image=$1
set -- help
. "$INSTALL" >/dev/null
LOG=$WORK/log REGION=cn
# 前 UNREACHABLE 次探测连不上。
reachable() { UNREACHABLE=$((UNREACHABLE - 1)); [ "$UNREACHABLE" -lt 0 ]; }
sleep() { echo "sleep $1" >>"$WORK/calls"; }
pull "$image" force
echo "继续执行"
EOF

slow='failed to do request: Get "https://ghcr.nju.edu.cn/v2/": net/http: timeout awaiting response headers'
code=0
unreachable=0
check() { # 说明 预期退出码 预期的 docker pull 和等待 docker 的结果...
  local name=$1 status=$2 expected=$3 result=0 calls
  shift 3
  if [ $# -gt 0 ]; then printf '%s\n' "$@"; fi >"$work/replies"
  : >"$work/calls"; : >"$work/log"
  WORK=$work INSTALL=$install UNREACHABLE=$unreachable PATH=$work/bin:$PATH bash "$work/run.sh" ghcr.io/a/b:latest >"$work/out" 2>&1 || result=$?
  calls=$(sed -nE 's#^pull (ghcr[^/]*)/.*#\1#p; s/^sleep (.*)/\1/p' "$work/calls" | xargs)
  if [ "$result" = "$status" ] && [ "$calls" = "$expected" ] && ! grep -q 安装中断 "$work/out" && [ ! -s "$work/replies" ]; then
    echo "✓ $name"
  else
    echo "✗ $name：退出码 $result，过程 $calls"; cat "$work/out"; code=1
  fi
}

nju=ghcr.nju.edu.cn
check "一次成功" 0 "$nju" ok
check "超时后重试成功，不换来源" 0 "$nju 10 $nju 20 $nju" "$slow" "$slow" ok
check "重试三次仍失败，换来源" 0 "$nju 10 $nju 20 $nju ghcr.io" "$slow" "$slow" "$slow" ok
check "镜像不存在，直接换来源" 0 "$nju ghcr.io" "manifest for a/b:latest not found: manifest unknown" ok
check "没有权限，直接换来源" 0 "$nju ghcr.io" "pull access denied for a/b" ok
check "20 分钟没下完，直接换来源" 0 "$nju ghcr.io" timeout ok
check "所有来源都失败，停止并退出" 1 "$nju 10 $nju 20 $nju ghcr.io 10 ghcr.io 20 ghcr.io" "$slow" "$slow" "$slow" "$slow" "$slow" "$slow"
unreachable=1 check "第一次探测没连上，仍用原来的来源" 0 "$nju" ok
unreachable=2 check "两次都连不上，换来源" 0 ghcr.io ok
grep -q "连不上 $nju" "$work/out" || { echo "✗ 没有提示换来源"; code=1; }
unreachable=4 check "所有来源都连不上，停止并退出" 1 ""

# ---------- 更新 ----------

# 两个版本的脚本，区别是自带的 Wings 版本。
sed "s#^LOG=.*#LOG=$work/log#" "$install" >"$work/old.sh"
sed 's#wings:v[0-9.]*}#wings:v9.9.9}#' "$work/old.sh" >"$work/new.sh"
echo 'if then' >"$work/broken.sh"
update() { # 说明 运行的脚本（installed 是已安装的那份） 镜像里的脚本 更新后应该装着的脚本 预期的 Wings 版本
  local name=$1 run=$2 image=$3 expected=$4 wings=$5 dir=$work/dir result=0 problem=''
  rm -rf "$dir" "$work/image-script"
  mkdir -p "$dir"/{nginx,backups,data/{var,nginx,certs,extensions,extension-assets}}
  touch "$dir/compose.yaml"
  printf 'PANEL_IMAGE=ghcr.io/a/b:latest\nWINGS_IMAGE=ghcr.io/pterodactyl/wings:v1.0.0\n' >"$dir/.env"
  install -m 755 "$work/old.sh" "$dir/install.sh"
  [ "$image" = none ] || cp "$work/$image.sh" "$work/image-script"
  if [ "$run" = installed ]; then run=$dir/install.sh; else run=$work/$run.sh; fi
  printf 'ok\nok\n' >"$work/replies"
  : >"$work/calls"
  WORK=$work PRO_DIR=$dir PRO_REGION=cn PATH=$work/bin:$PATH bash "$run" update >"$work/out" 2>&1 || result=$?
  [ "$result" = 0 ] || problem+=" 退出码 $result"
  cmp -s "$dir/install.sh" "$work/$expected.sh" || problem+=" 装着的脚本不对"
  [ -x "$dir/install.sh" ] || problem+=" 脚本不能执行"
  [ ! -e "$dir/.install.sh.new" ] || problem+=" 留下了临时文件"
  grep -qx "WINGS_IMAGE=.*:$wings" "$dir/.env" || problem+=" Wings 版本不对"
  [ "$(grep -c mariadb-dump "$work/calls")" = 1 ] || problem+=" 备份次数不是 1"
  [ "$(grep -c '^pull .*/a/b:latest' "$work/calls")" = 1 ] || problem+=" 面板下载次数不是 1"
  [ "$(grep -c 'artisan migrate' "$work/calls")" = 1 ] || problem+=" 数据库更新次数不是 1"
  [ "$(grep -c 更新完成 "$work/out")" = 1 ] || problem+=" 没有完成"
  if [ -z "$problem" ]; then echo "✓ $name"; else echo "✗ $name：$problem"; cat "$work/out"; code=1; fi
}
current=$(sed -nE 's#.*wings:(v[0-9.]+)}.*#\1#p' "$install")
update "换成镜像里的新脚本，由它完成更新" installed new new v9.9.9
update "脚本没有变化" installed old old "$current"
update "旧镜像里没有脚本，继续用现在的" installed none old "$current"
update "镜像里的脚本不完整，继续用现在的" installed broken old "$current"
update "用另外下载的新脚本更新" new new new v9.9.9
exit $code
