#!/usr/bin/env bash
# 翼龙面板pro 一键部署
#
#   bash install.sh              安装面板，并把这台机器作为节点
#   bash install.sh help         查看全部命令
#
# 用 Docker 运行，数据都在 /opt/pterodactyl-pro。Wings 使用官方原版镜像。
set -Eeuo pipefail

PANEL_IMAGE=${PANEL_IMAGE:-ghcr.io/OWNER/pterodactyl-panel-pro:latest}
WINGS_IMAGE=${WINGS_IMAGE:-ghcr.io/pterodactyl/wings:v1.13.6}
DATABASE_IMAGE=docker.io/library/mariadb:11.4
CACHE_IMAGE=docker.io/library/redis:7.4-alpine
DIR=${PRO_DIR:-/opt/pterodactyl-pro}
LOG=/var/log/pterodactyl-pro-install.log

# ---------- 输出和提问 ----------

if [ -t 1 ]; then B=$'\e[1m' G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' N=$'\e[0m'; else B='' G='' Y='' R='' N=''; fi
step() { printf '\n%s%s%s\n' "$B" "$*" "$N"; }
ok() { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
note() { printf '  %s\n' "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
die() { printf '\n%s错误：%s%s\n' "$R" "$1" "$N" >&2; shift; for line in "$@"; do printf '  %s\n' "$line" >&2; done; exit 1; }
trap 'printf "\n%s安装中断（第 %s 行）。详细记录在 %s%s\n" "$R" "$LINENO" "$LOG" "$N" >&2' ERR

ASSUME_YES=0
# 从终端读取回答，标准输入被占用时也能用。
interactive() { [ "$ASSUME_YES" = 0 ] && { : </dev/tty; } 2>/dev/null; }
ask() { # 问题 默认值
  local answer=
  if interactive; then read -r -p "  $1${2:+ [$2]}：" answer </dev/tty; fi
  printf '%s' "${answer:-$2}"
}
confirm() { # 问题 默认(y/n)。加了 --yes 就直接执行
  local answer
  [ "$ASSUME_YES" = 1 ] && return
  answer=$(ask "$1（y/n）" "$2")
  [[ $answer = [yY]* ]]
}
random() { head -c 64 /dev/urandom | base64 -w0 | tr -dc 'A-Za-z0-9' | head -c "$1"; }
quiet() { "$@" >>"$LOG" 2>&1; }

# ---------- 环境检查 ----------

need_root() { [ "$(id -u)" = 0 ] || die "请用 root 运行" "sudo bash $0 ${COMMAND:-}"; }

check_system() {
  step "检查系统"
  [ -r /etc/os-release ] || die "无法识别系统"
  # shellcheck disable=SC1091
  . /etc/os-release
  case "$(uname -m)" in x86_64 | aarch64) ;; *) die "不支持 $(uname -m) 架构，需要 x86_64 或 aarch64" ;; esac
  command -v systemctl >/dev/null || die "需要使用 systemd 的 Linux 系统"
  if command -v systemd-detect-virt >/dev/null; then
    case "$(systemd-detect-virt || true)" in
      openvz | lxc) warn "这是 $(systemd-detect-virt) 虚拟化的服务器，可能无法运行 Docker" ;;
    esac
  fi
  MEMORY=$(awk '/^MemTotal/{print int($2/1024)}' /proc/meminfo)
  DISK=$(df -Pm /var/lib | awk 'NR==2{print $4}')
  ok "${PRETTY_NAME:-$ID}，内存 ${MEMORY} MB，可用磁盘 $((DISK / 1024)) GB"
  [ "$MEMORY" -ge 1800 ] || warn "内存不足 2 GB，面板可以运行，但很难再开游戏服务器"
  [ "$DISK" -ge 10240 ] || die "可用磁盘不足 10 GB"
  command -v curl >/dev/null || install_packages curl
}

install_packages() {
  if command -v apt-get >/dev/null; then quiet apt-get update && quiet env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
  elif command -v dnf >/dev/null; then quiet dnf install -y "$@"
  else quiet yum install -y "$@"; fi || die "安装 $* 失败" "详细记录在 $LOG"
}

# 能不能直接访问国外网站，决定先用国内镜像还是官方源。可以用 PRO_REGION=cn 或 global 指定。
detect_region() {
  REGION=${PRO_REGION:-}
  [ -n "$REGION" ] && return
  if curl -fsS -m 5 -o /dev/null https://www.google.com/generate_204 2>/dev/null; then REGION=global; else REGION=cn; fi
}

reachable() { [[ $(curl -sS -m "${2:-8}" -o /dev/null -w '%{http_code}' "$1" 2>/dev/null) = [2-4]* ]]; }

port_used() { [ -n "$(ss -Hltn "sport = :$1" 2>/dev/null)" ]; }

# ---------- Docker ----------

install_docker() {
  step "准备 Docker"
  if command -v docker >/dev/null; then
    quiet systemctl enable --now docker || true
    quiet docker info || die "已经安装了 Docker，但没有正常运行" "请先运行 systemctl status docker 查看原因"
    if docker compose version >/dev/null 2>&1; then ok "已安装 Docker $(docker version -f '{{.Server.Version}}')"; return; fi
    die "已安装的 Docker 缺少 Compose 插件" "请安装 docker-compose-plugin 后重新运行。为了不影响现有容器，脚本不会改动已有的 Docker"
  fi

  local mirrors=(mirrors.aliyun.com/docker-ce mirrors.tuna.tsinghua.edu.cn/docker-ce mirrors.cloud.tencent.com/docker-ce download.docker.com)
  [ "$REGION" = global ] && mirrors=(download.docker.com "${mirrors[@]:0:3}")
  local mirror
  for mirror in "${mirrors[@]}"; do
    reachable "https://$mirror/linux/" || continue
    note "从 $mirror 安装，需要一两分钟"
    if docker_from "https://$mirror/linux"; then
      quiet systemctl enable --now docker
      ok "已安装 Docker $(docker version -f '{{.Server.Version}}')"
      return
    fi
    warn "从 $mirror 安装失败，换一个来源"
  done
  die "安装 Docker 失败" "详细记录在 $LOG" "也可以手动安装 Docker 后重新运行这个脚本"
}

docker_from() { # 软件源地址
  local packages=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
  # shellcheck disable=SC1091
  . /etc/os-release
  if command -v apt-get >/dev/null; then
    local family=debian codename=${VERSION_CODENAME:-}
    [[ " $ID ${ID_LIKE:-} " = *" ubuntu "* ]] && family=ubuntu codename=${UBUNTU_CODENAME:-$codename}
    [ -n "$codename" ] || return 1
    quiet apt-get update && quiet apt-get install -y ca-certificates || return 1
    install -m 0755 -d /etc/apt/keyrings
    quiet curl -fsSL -m 30 "$1/$family/gpg" -o /etc/apt/keyrings/docker.asc || return 1
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] $1/$family $codename stable" >/etc/apt/sources.list.d/docker.list
    quiet apt-get update && quiet env DEBIAN_FRONTEND=noninteractive apt-get install -y "${packages[@]}"
  else
    # 国内的 RHEL 系发行版版本号各不相同，按 glibc 版本选择兼容的软件包。
    local glibc release manager=yum
    glibc=$(ldd --version | awk 'NR==1{print $NF}')
    release=7
    [ "$(printf '%s\n2.28\n' "$glibc" | sort -V | head -1)" = 2.28 ] && release=8
    [ "$(printf '%s\n2.34\n' "$glibc" | sort -V | head -1)" = 2.34 ] && release=9
    [ "$(printf '%s\n2.39\n' "$glibc" | sort -V | head -1)" = 2.39 ] && release=10
    command -v dnf >/dev/null && manager=dnf
    cat >/etc/yum.repos.d/docker-ce.repo <<EOF
[docker-ce-stable]
name=Docker CE Stable
baseurl=$1/centos/$release/\$basearch/stable
enabled=1
gpgcheck=1
gpgkey=$1/centos/gpg
EOF
    if [ "$manager" = dnf ]; then quiet dnf install -y --allowerasing "${packages[@]}"; else quiet yum install -y "${packages[@]}"; fi
  fi
}

image_sources() { # 镜像：列出可以拉取它的地址
  local path=${1#*/}
  case "$1" in
    ghcr.io/*) [ "$REGION" = cn ] && echo "ghcr.nju.edu.cn/$path"; echo "$1"; [ "$REGION" = cn ] || echo "ghcr.nju.edu.cn/$path" ;;
    docker.io/*)
      [ "$REGION" = global ] && echo "$1"
      printf '%s\n' "docker.m.daocloud.io/$path" "docker.1ms.run/$path" "docker.1panel.live/$path" "public.ecr.aws/docker/$path"
      [ "$REGION" = cn ] && echo "$1" ;;
    *) echo "$1" ;;
  esac
  return 0
}

pull() { # 镜像 [force]
  if [ "${2:-}" != force ] && docker image inspect "$1" >/dev/null 2>&1; then ok "${1##*/} 已在本机"; return; fi
  local source host attempt output code
  while read -r source; do
    host=${source%%/*}
    [ "$host" = docker.io ] && host=registry-1.docker.io
    # 域名解析偶尔要好几秒，第一次没连上就多等一会儿再试。
    if ! reachable "https://$host/v2/" && ! reachable "https://$host/v2/" 15; then note "连不上 $host，换一个来源"; continue; fi
    note "从 $host 拉取 ${1##*/}"
    # 刚发布的镜像，镜像站第一次取时可能超时，过一会儿就好。已经下完的层不会重新下载。
    for attempt in 1 2 3; do
      code=0
      output=$(timeout 1200 docker pull "$source" 2>&1 | tee -a "$LOG" || exit $?) || code=$?
      if [ "$code" = 0 ]; then
        if [ "$source" != "$1" ]; then docker tag "$source" "$1"; quiet docker rmi "$source" || true; fi
        ok "${1##*/} 已就绪"
        return
      fi
      # 二十分钟还没下完，或者镜像不存在、没有权限、磁盘满了，重试没有用。
      [ "$code" = 124 ] && break
      [[ $output =~ (manifest unknown|not found|denied|unauthorized|no space left) ]] && break
      [ "$attempt" = 3 ] && break
      note "下载中断，$((attempt * 10)) 秒后重试"
      sleep $((attempt * 10))
    done
    warn "从 $host 拉取失败，换一个来源"
  done < <(image_sources "$1")
  die "拉取 $1 失败，所有来源都试过了" "详细记录在 $LOG" "也可以在别的机器上 docker save，再到这台机器 docker load，然后重新运行"
}

# ---------- 安装 ----------

ask_address() {
  step "访问方式"
  if [ -z "${URL:-}" ]; then
    local ip mode
    ip=$(curl -4fsS -m 5 https://4.ipw.cn 2>/dev/null || curl -4fsS -m 5 https://ipinfo.io/ip 2>/dev/null || hostname -I | awk '{print $1}')
    note "1. 用 IP 或域名访问，不加密（http）"
    note "2. 用域名访问，自动申请证书（https）。域名要已经解析到这台服务器"
    note "3. 已经有宝塔、1Panel 或 nginx，由它们转发到面板"
    mode=$(ask "请选择" 1)
    case "$mode" in
      1) URL="http://$(ask "IP 或域名" "$ip")"; PORT=$(ask "端口" 80); [ "$PORT" = 80 ] || URL="$URL:$PORT" ;;
      2) URL="https://$(ask "域名" "")"; EMAIL=$(ask "邮箱（证书快到期时接收提醒）" "") ;;
      3) URL=$(ask "最终访问的完整网址，例如 https://panel.example.com" ""); PROXY=1; PORT=$(ask "面板监听的本机端口" 8800) ;;
      *) die "请输入 1、2 或 3" ;;
    esac
  fi
  URL=${URL%/}
  [[ $URL =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || die "网址不正确：$URL" "例如 http://1.2.3.4 或 https://panel.example.com"
  HOST=${URL#*://}
  HOST=${HOST%%:*}
  [[ $HOST = *.* ]] || die "网址不正确：$URL" "需要完整的域名或 IP"

  if [ "${PROXY:-0}" = 1 ]; then
    PORT=${PORT:-8800}
    PORTS="[\"127.0.0.1:$PORT:80\"]"
  elif [[ $URL = https://* ]]; then
    [ "$URL" = "https://$HOST" ] || die "自动申请证书时只能使用默认的 443 端口"
    [[ ! $HOST =~ ^[0-9.]+$ ]] || die "IP 地址不能自动申请证书，请使用域名，或选择不加密的方式"
    [[ ${EMAIL:-} = *@*.* ]] || die "申请证书需要邮箱" "用 --email 指定"
    PORT=443
    PORTS='["80:80", "443:443"]'
  else
    PORT=${URL##*:}
    [[ $PORT =~ ^[0-9]+$ ]] || PORT=80
    PORTS="[\"$PORT:80\"]"
  fi
  local port
  for port in $PORT $([[ $PORTS = *443* ]] && echo 80) 2022; do
    port_used "$port" && die "端口 $port 已被占用" "$(ss -Hltnp "sport = :$port" | head -1)" "请先停掉占用的程序，或者换一个端口"
  done
  ok "面板网址：$URL"
}

ask_admin() {
  step "管理员账号"
  ADMIN_EMAIL=${ADMIN_EMAIL:-$(ask "邮箱" "admin@$([[ $HOST =~ ^[0-9.]+$ ]] && echo example.com || echo "$HOST")")}
  ADMIN_USER=${ADMIN_USER:-$(ask "用户名" admin)}
  ADMIN_PASSWORD=${ADMIN_PASSWORD:-$(random 16)}
  ok "$ADMIN_USER（$ADMIN_EMAIL），密码在安装完成后显示"
}

# Docker 的网段可能和已有的网络冲突，找两个没用过的。
free_subnet() { # 跳过的网段
  local used n
  used=$(docker network ls -q | xargs -r docker network inspect -f '{{range .IPAM.Config}}{{.Subnet}} {{end}}'; ip -4 route | awk '{print $1}')
  for n in $(seq 30 1 31) $(seq 20 1 29); do
    [ "172.$n.0.0/16" = "${1:-}" ] && continue
    grep -qE "(^|[[:space:]])172\.$n\." <<<"$used" || { echo "172.$n.0.0/16"; return; }
  done
  die "找不到空闲的网段给容器使用"
}

write_files() {
  step "写入配置"
  mkdir -p "$DIR"/{data/{database,redis,var,nginx,certs,logs,extensions,extension-assets},nginx,backups}
  chmod 700 "$DIR"
  local network password
  network=$(free_subnet)
  # 以前装过 Wings 时沿用它的网络，已有的游戏容器还在里面。
  GAME_SUBNET=$(docker network inspect pterodactyl_nw -f '{{range .IPAM.Config}}{{println .Subnet}}{{end}}' 2>/dev/null | grep -F . || true)
  GAME_SUBNET=${GAME_SUBNET:-$(free_subnet "$network")}
  # 上次没装完时数据库可能已经建好，密码要沿用。
  password=$(sed -n 's/^DB_PASSWORD=//p' "$DIR/.env" 2>/dev/null || true)
  password=${password:-$(random 32)}
  umask 077
  cat >"$DIR/.env" <<EOF
# 翼龙面板pro 的设置。修改后运行 bash $DIR/install.sh restart 生效。
PANEL_IMAGE=$PANEL_IMAGE
WINGS_IMAGE=$WINGS_IMAGE
APP_URL=$URL
APP_TIMEZONE=Asia/Shanghai
APP_SERVICE_AUTHOR=$ADMIN_EMAIL
DB_PASSWORD=$password
# 自动申请证书使用的邮箱，不用 https 或由其他程序转发时留空
LE_EMAIL=$([ "${PROXY:-0}" = 1 ] || [[ $URL = http://* ]] || echo "$EMAIL")
# 面板前面有反向代理时填 *，才能记录到访客的真实 IP
TRUSTED_PROXIES=$([ "${PROXY:-0}" = 1 ] && echo '*')
# 节点拉取 ghcr.io 游戏镜像时使用的镜像站，留空直接使用 ghcr.io
PRO_GHCR_MIRROR=$([ "$REGION" = cn ] && echo ghcr.nju.edu.cn)
PRO_LOCAL_NODE=$HOST
EOF
  cat >"$DIR/compose.yaml" <<EOF
# 由一键部署脚本生成。需要调整时，请写到 compose.override.yaml，更新时不会被覆盖。
name: pterodactyl-pro

services:
  database:
    image: $DATABASE_IMAGE
    restart: unless-stopped
    environment:
      MARIADB_DATABASE: panel
      MARIADB_USER: pterodactyl
      MARIADB_PASSWORD: \${DB_PASSWORD}
      MARIADB_RANDOM_ROOT_PASSWORD: "yes"
    volumes: ["./data/database:/var/lib/mysql:z"]
    healthcheck:
      test: ["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"]
      interval: 5s
      retries: 60

  cache:
    image: $CACHE_IMAGE
    restart: unless-stopped
    command: ["redis-server", "--appendonly", "yes"]
    volumes: ["./data/redis:/data:z"]
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 5s
      retries: 20

  panel:
    image: \${PANEL_IMAGE}
    restart: unless-stopped
    stop_grace_period: 90s
    depends_on:
      database: { condition: service_healthy }
      cache: { condition: service_healthy }
    ports: $PORTS
    # 让 Wings 用面板的域名也能直接连到面板，不经过公网。
    networks: { default: { aliases: ["$([[ $HOST =~ ^[0-9.]+$ ]] && echo panel || echo "$HOST")"] } }
    volumes:
      - "./data/var:/app/var:z"
      - "./data/nginx:/etc/nginx/http.d:z"
      - "./data/certs:/etc/letsencrypt:z"
      - "./data/logs:/app/storage/logs:z"
      - "./data/extensions:/app/extensions:z"
      - "./data/extension-assets:/app/public/assets/extensions:z"
      - "./nginx:/etc/nginx/pro.d:ro,z"
    environment:
      APP_URL: \${APP_URL}
      APP_TIMEZONE: \${APP_TIMEZONE}
      APP_SERVICE_AUTHOR: \${APP_SERVICE_AUTHOR}
      APP_ENVIRONMENT_ONLY: "false"
      LE_EMAIL: \${LE_EMAIL:-}
      TRUSTED_PROXIES: \${TRUSTED_PROXIES:-}
      DB_HOST: database
      DB_DATABASE: panel
      DB_USERNAME: pterodactyl
      DB_PASSWORD: \${DB_PASSWORD}
      CACHE_STORE: redis
      SESSION_DRIVER: redis
      SESSION_CONNECTION: sessions
      QUEUE_CONNECTION: redis
      REDIS_HOST: cache
      # 谷歌验证码在国内打不开，开着会无法登录。遥测会把数据发给官方，默认关闭。
      RECAPTCHA_ENABLED: "false"
      PTERODACTYL_TELEMETRY_ENABLED: "false"
      PRO_GHCR_MIRROR: \${PRO_GHCR_MIRROR:-}
      PRO_LOCAL_NODE: \${PRO_LOCAL_NODE:-}

  wings:
    image: \${WINGS_IMAGE}
    restart: unless-stopped
    tty: true
    depends_on: { panel: { condition: service_healthy } }
    ports: ["2022:2022"]
    environment:
      TZ: \${APP_TIMEZONE}
      WINGS_UID: 988
      WINGS_GID: 988
      WINGS_USERNAME: pterodactyl
    # 游戏容器由宿主机的 Docker 运行，这些目录在容器内外的路径必须一致。
    security_opt: ["label=disable"]
    volumes:
      - "/var/run/docker.sock:/var/run/docker.sock"
      - "/var/lib/docker/containers:/var/lib/docker/containers"
      - "/etc/pterodactyl:/etc/pterodactyl"
      - "/var/lib/pterodactyl:/var/lib/pterodactyl"
      - "/var/log/pterodactyl:/var/log/pterodactyl"
      - "/tmp/pterodactyl:/tmp/pterodactyl"
      - "/run/wings:/run/wings"
      - "/etc/ssl/certs:/etc/ssl/certs:ro"

networks:
  default:
    ipam: { config: [{ subnet: "$network" }] }
EOF
  cat >"$DIR/nginx/wings.conf" <<'EOF'
# 把节点的请求转发给 Wings，这样节点和面板共用一个域名和端口。
location ~ ^/(api/(servers|system|transfers|update|deauthorize-user)|download/(backup|file)|upload/file)(/|$) {
    resolver 127.0.0.11 valid=10s;
    set $wings wings:8080;
    proxy_pass http://$wings;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $http_connection;
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_read_timeout 1h;
    proxy_send_timeout 1h;
    client_max_body_size 0;
}
EOF
  chmod 755 "$DIR/nginx"
  chmod 644 "$DIR/nginx/wings.conf"
  umask 022
  if [ "$(readlink -f "$0")" != "$DIR/install.sh" ]; then install -m 755 "$0" "$DIR/install.sh"; fi
  ok "配置在 $DIR"
}

compose() { docker compose --project-directory "$DIR" "$@" </dev/null; }
artisan() { compose exec -T -u nginx panel php artisan "$@"; }

request_certificate() {
  [[ $URL = https://* ]] && [ "${PROXY:-0}" != 1 ] || return 0
  step "申请证书"
  if [ ! -s "$DIR/data/certs/live/$HOST/fullchain.pem" ]; then
    # 在启动面板之前单独申请。交给面板自己申请的话，失败后会不断重启重试，很快用完证书机构的次数限制。
    local output
    if ! output=$(compose run --rm --no-deps -p 80:80 --entrypoint certbot panel certonly --standalone --non-interactive --agree-tos --email "$EMAIL" --domains "$HOST" 2>&1); then
      echo "$output" >>"$LOG"
      sed -n '/Saving debug log/,$p' <<<"$output" | sed '1d; /See the logfile/d; /^$/d; s/^/  /' >&2
      die "证书申请失败" "常见原因：域名没有解析到这台服务器、云平台的安全组没有放行 80 端口、国内服务器的域名没有备案" \
        "解决后重新运行这个脚本，会接着装。也可以先选择不加密的方式"
    fi
  fi
  ok "$HOST 的证书已就绪，会自动续期"
}

start_panel() {
  step "启动面板"
  quiet compose up -d --wait database cache || die "数据库没有正常启动" "运行 docker compose --project-directory $DIR logs database 查看原因"
  ok "数据库已启动"
  quiet compose run --rm --no-deps panel php artisan migrate --seed --force --no-interaction || die "初始化数据库失败" "详细记录在 $LOG"
  ok "数据库已初始化"
  quiet compose up -d --wait panel || die "面板没有正常启动" "运行 docker compose --project-directory $DIR logs panel 查看原因"
  ok "面板已启动"
}

create_admin() {
  # 密码用环境变量传入，不出现在进程列表里。
  ADMIN_EMAIL=$ADMIN_EMAIL ADMIN_USER=$ADMIN_USER ADMIN_PASSWORD=$ADMIN_PASSWORD \
    compose exec -T -u nginx -e ADMIN_EMAIL -e ADMIN_USER -e ADMIN_PASSWORD panel php artisan tinker --execute='
      $user = Pterodactyl\Models\User::query()->where("username", getenv("ADMIN_USER"))->orWhere("email", getenv("ADMIN_EMAIL"))->first();
      if ($user) {
          app(Pterodactyl\Contracts\Users\UpdatesUserPasswords::class)->update($user, getenv("ADMIN_PASSWORD"));
          echo "ADMIN_OK";
      } else {
          $code = Illuminate\Support\Facades\Artisan::call("p:user:make", ["--email" => getenv("ADMIN_EMAIL"), "--username" => getenv("ADMIN_USER"),
              "--name-first" => "系统", "--name-last" => "管理员", "--password" => getenv("ADMIN_PASSWORD"), "--admin" => 1]);
          echo $code === 0 ? "ADMIN_OK" : Illuminate\Support\Facades\Artisan::output();
      }' >"$DIR/.admin" 2>&1 || true
  if ! grep -q ADMIN_OK "$DIR/.admin"; then cat "$DIR/.admin" >&2; rm -f "$DIR/.admin"; die "创建管理员失败"; fi
  rm -f "$DIR/.admin"
  ok "管理员已创建"
}

start_wings() {
  step "启动节点"
  mkdir -p /etc/pterodactyl /var/lib/pterodactyl /var/log/pterodactyl /tmp/pterodactyl /run/wings
  if [ ! -s /etc/pterodactyl/config.yml ]; then
    # 给系统和面板留出 1 GB 内存、10 GB 磁盘。
    local memory=$((MEMORY - 1024)) disk=$((DISK - 10240)) panel=http://panel dns=()
    [ "$memory" -ge 512 ] || memory=512
    [ "$disk" -ge 5120 ] || disk=5120
    [ -n "$(sed -n 's/^LE_EMAIL=//p' "$DIR/.env")" ] && panel=$URL
    # Wings 默认使用 1.1.1.1，在国内经常连不上。
    [ "$REGION" = cn ] && dns=("--dns=223.5.5.5,119.29.29.29")
    umask 077
    artisan pro:node --memory="$memory" --disk="$disk" --ports="$GAME_PORTS" --panel="$panel" --subnet="$GAME_SUBNET" "${dns[@]}" >/etc/pterodactyl/config.yml.new ||
      { cat /etc/pterodactyl/config.yml.new >&2; rm -f /etc/pterodactyl/config.yml.new; die "登记节点失败"; }
    mv /etc/pterodactyl/config.yml.new /etc/pterodactyl/config.yml
    umask 022
  else
    warn "/etc/pterodactyl/config.yml 已存在，沿用原来的节点配置"
  fi
  quiet compose up -d wings || die "Wings 没有正常启动"
  for _ in $(seq 30); do
    # 没有带密钥的请求会返回 401，说明 面板 → Wings 的转发已经打通。
    [ "$(compose exec -T panel curl -s -o /dev/null -w '%{http_code}' http://wings:8080/api/system)" = 401 ] && { ok "节点已连接"; return; }
    sleep 2
  done
  compose logs --tail 20 wings >&2
  die "节点没有正常启动"
}

open_firewall() {
  local ports=(2022/tcp) port
  [ "${PROXY:-0}" = 1 ] || ports+=("$PORT/tcp")
  [[ $PORTS = *443* ]] && ports+=(80/tcp)
  local range=${GAME_PORTS//,/ }
  if command -v ufw >/dev/null && [[ $(ufw status 2>/dev/null) = *"Status: active"* ]]; then
    for port in "${ports[@]}"; do quiet ufw allow "$port"; done
    for port in $range; do quiet ufw allow "${port/-/:}/tcp"; quiet ufw allow "${port/-/:}/udp"; done
    ok "已在 ufw 放行需要的端口"
  elif command -v firewall-cmd >/dev/null && quiet firewall-cmd --state; then
    for port in "${ports[@]}"; do quiet firewall-cmd --permanent --add-port="$port"; done
    for port in $range; do quiet firewall-cmd --permanent --add-port="$port/tcp" --add-port="$port/udp"; done
    quiet firewall-cmd --reload
    ok "已在 firewalld 放行需要的端口"
  fi
}

summary() {
  cat <<EOF

$G$B安装完成$N

  面板网址    $URL
  管理员      $ADMIN_USER（$ADMIN_EMAIL）
  密码        $ADMIN_PASSWORD
  ${Y}密码只显示这一次，请现在记下来。$N

  请在云服务器的安全组里放行这些端口：
    面板      $([ "${PROXY:-0}" = 1 ] && echo "由您的 nginx 决定" || echo "${PORTS//[\[\]\"]/}" | sed -E 's/:[0-9]+//g')（TCP）
    SFTP      2022（TCP）
    游戏      $GAME_PORTS（TCP 和 UDP）
EOF
  if [ "${PROXY:-0}" = 1 ]; then
    cat <<EOF

  请在宝塔、1Panel 或 nginx 里新建网站 $HOST，反向代理到 http://127.0.0.1:$PORT，
  并开启 WebSocket 支持，否则控制台连不上。
EOF
  fi
  cat <<EOF

  发送邮件（找回密码等）需要在后台的“设置 → 邮件”里填写 SMTP。

  常用命令
    bash $DIR/install.sh update      更新
    bash $DIR/install.sh backup      备份面板数据
    bash $DIR/install.sh password    重设管理员密码
    bash $DIR/install.sh help        查看全部命令
EOF
}

command_install() {
  need_root
  [ ! -f "$DIR/.installed" ] || die "已经安装过了：$DIR" "更新请运行 bash $DIR/install.sh update" "要重新安装，请先运行 bash $DIR/install.sh uninstall"
  [[ $PANEL_IMAGE != *OWNER* ]] || die "这份脚本还没有填写面板镜像的地址" "请从项目的发布页面下载，或用环境变量 PANEL_IMAGE 指定"
  if [ -s /etc/pterodactyl/config.yml ] && [ ! -d "$DIR" ]; then
    die "这台机器已经装有 Wings，继续安装会和它冲突" "配置文件：/etc/pterodactyl/config.yml" "如果不再需要它，请先停止原来的 Wings，并把这个文件移到别处"
  fi
  : >"$LOG"
  chmod 600 "$LOG"
  printf '%s翼龙面板pro 一键部署%s\n' "$B" "$N"
  check_system
  detect_region
  [ "$REGION" = cn ] && note "使用国内镜像"
  if [ -f "$DIR/compose.yaml" ]; then
    note "上次没有装完，这次接着装"
    quiet compose down || true
  fi
  # 需要回答的问题都放在前面，后面可以不用守着。
  ask_address
  ask_admin
  install_docker
  step "下载镜像"
  local image
  for image in "$DATABASE_IMAGE" "$CACHE_IMAGE" "$PANEL_IMAGE" "$WINGS_IMAGE"; do pull "$image"; done
  write_files
  request_certificate
  start_panel
  create_admin
  start_wings
  open_firewall
  touch "$DIR/.installed"
  summary
}

# ---------- 日常维护 ----------

need_installed() {
  need_root
  [ -f "$DIR/compose.yaml" ] || die "没有找到安装：$DIR" "先运行 bash $0 安装"
}

command_backup() {
  need_installed
  local name
  name="$DIR/backups/$(date +%Y%m%d-%H%M%S)"
  umask 077
  mkdir -p "$name"
  compose exec -T database sh -c 'mariadb-dump --single-transaction --routines -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" "$MARIADB_DATABASE"' | gzip >"$name/database.sql.gz"
  gzip -t "$name/database.sql.gz"
  [ "$(gzip -dc "$name/database.sql.gz" | tail -c 200 | grep -c 'Dump completed')" = 1 ] || die "数据库备份不完整：$name"
  tar -C "$DIR" -czf "$name/files.tar.gz" .env compose.yaml nginx data/var data/nginx data/certs data/extensions data/extension-assets
  [ -f /etc/pterodactyl/config.yml ] && cp -p /etc/pterodactyl/config.yml "$name/wings.yml"
  umask 022
  ok "已备份到 $name（$(du -sh "$name" | cut -f1)）"
  note "备份里有密码和密钥，请妥善保管。游戏服务器的文件在 /var/lib/pterodactyl/volumes，不在备份里。"
}

command_restore() {
  need_installed
  local source=${ARGUMENTS[0]:-}
  [ -s "$source/database.sql.gz" ] && [ -s "$source/files.tar.gz" ] || die "请指定备份目录" "bash $0 restore $DIR/backups/日期" "现有的备份：$(ls "$DIR/backups" 2>/dev/null | tr '\n' ' ')"
  gzip -t "$source/database.sql.gz" "$source/files.tar.gz" || die "备份文件已损坏"
  : >"$LOG"
  warn "面板现在的数据会被备份里的内容覆盖。游戏服务器的文件不受影响。"
  confirm "确定要恢复吗" n || { note "已取消"; return; }
  step "恢复"
  quiet compose stop panel wings
  # 数据库密码和访问方式沿用现在的设置，这样也能恢复到重新安装的机器上。
  tar -C "$DIR" -xzf "$source/files.tar.gz" data
  gzip -dc "$source/database.sql.gz" | docker compose --project-directory "$DIR" exec -T database sh -c 'mariadb -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" "$MARIADB_DATABASE"' ||
    die "导入数据库失败" "可以重新运行一次"
  [ -f "$source/wings.yml" ] && install -m 600 "$source/wings.yml" /etc/pterodactyl/config.yml
  quiet compose run --rm --no-deps panel php artisan migrate --force --no-interaction || die "更新数据库失败" "详细记录在 $LOG"
  quiet compose up -d --wait panel || die "面板没有正常启动" "运行 docker compose --project-directory $DIR logs panel 查看原因"
  quiet compose up -d wings
  ok "恢复完成"
  local host
  host=$(sed -n 's/^PRO_LOCAL_NODE=//p' "$DIR/.env")
  [[ $(artisan p:node:list --format=json 2>/dev/null) = *"$host"* ]] || warn "备份来自另一个网址，请在面板后台把节点的域名改成 $host"
}

# 面板镜像里带着同一版本的安装脚本。先换成它，再由它完成后面的更新，这样脚本的改动也能生效。
update_script() { # 面板镜像
  local new=$DIR/.install.sh.new same=0
  # v0.1.3 和更早的镜像里没有脚本，继续用现在的。
  if ! docker run --rm --network none --entrypoint cat "$1" /app/addons/install.sh >"$new" 2>>"$LOG" || ! bash -n "$new" 2>>"$LOG" || [ ! -s "$new" ]; then
    rm -f "$new"
    return
  fi
  cmp -s "$new" "$0" && same=1
  chmod 755 "$new"
  mv -f "$new" "$DIR/install.sh"
  [ "$same" = 0 ] || return 0
  ok "安装脚本已更新"
  PRO_UPDATING=1 PRO_REGION=$REGION exec bash "$DIR/install.sh" update
}

command_update() {
  need_installed
  # 旧脚本已经备份并下载了面板，由新脚本接着更新。
  local continued=${PRO_UPDATING:-0} panel wings
  [ "$continued" = 1 ] || : >"$LOG"
  detect_region
  panel=$(sed -n 's/^PANEL_IMAGE=//p' "$DIR/.env")
  if [ "$continued" != 1 ]; then
    step "备份"
    command_backup
    step "下载新版本"
    pull "$panel" force
    update_script "$panel"
  fi
  wings=$(sed -n 's/^WINGS_IMAGE=//p' "$DIR/.env")
  # 脚本自带的 Wings 版本更新时跟着更新。
  if [ "$wings" != "$WINGS_IMAGE" ]; then sed -i "s#^WINGS_IMAGE=.*#WINGS_IMAGE=$WINGS_IMAGE#" "$DIR/.env"; wings=$WINGS_IMAGE; fi
  pull "$wings" force
  step "更新"
  quiet compose stop panel
  quiet compose run --rm --no-deps panel php artisan migrate --seed --force --no-interaction || die "更新数据库失败，面板已停止" "详细记录在 $LOG" "备份在 $DIR/backups"
  quiet compose up -d --wait panel || die "新版本没有正常启动" "运行 docker compose --project-directory $DIR logs panel 查看原因"
  quiet compose up -d wings
  [ ! -d "$DIR/data/extensions/billing-bridge" ] || quiet artisan p:extension:install /app/addons/billing-bridge --enable --replace --no-interaction || warn "计费对接扩展没有更新成功，请运行 bash $0 billing"
  quiet docker image prune -f || true
  ok "更新完成，游戏服务器不受影响"
}

command_password() {
  need_installed
  local user password
  user=$(ask "用户名或邮箱" admin)
  password=$(random 16)
  local result
  result=$(RESET_USER=$user RESET_PASSWORD=$password compose exec -T -u nginx -e RESET_USER -e RESET_PASSWORD panel php artisan tinker --execute='
    $user = Pterodactyl\Models\User::query()->where("username", getenv("RESET_USER"))->orWhere("email", getenv("RESET_USER"))->first();
    if ($user) { app(Pterodactyl\Contracts\Users\UpdatesUserPasswords::class)->update($user, getenv("RESET_PASSWORD")); echo "RESET_OK"; }')
  [[ $result = *RESET_OK* ]] || die "没有找到用户 $user"
  ok "$user 的新密码：$password"
}

command_billing() {
  need_installed
  : >"$LOG"
  quiet artisan p:extension:install /app/addons/billing-bridge --enable --replace --no-interaction || die "安装对接扩展失败" "详细记录在 $LOG"
  ok "计费系统对接扩展已启用"
  note "接着在面板后台创建 API 密钥，并在 WHMCS 里安装模块，步骤见发布页的说明。"
}

command_uninstall() {
  need_installed
  warn "将停止并删除面板和 Wings。"
  confirm "确定要卸载吗" n || { note "已取消"; return; }
  compose down
  ok "面板和 Wings 已停止并删除"
  local kept
  kept="$DIR.removed-$(date +%Y%m%d-%H%M%S)"
  mv "$DIR" "$kept"
  [ -f /etc/pterodactyl/config.yml ] && mv /etc/pterodactyl/config.yml "$kept/wings.yml"
  note "面板的数据保留在 $kept"
  note "游戏服务器的文件保留在 /var/lib/pterodactyl/volumes，正在运行的游戏容器没有停止"
  note "确认不需要后可以自行删除"
}

command_node() {
  need_root
  : >"$LOG"
  [ -n "${NODE_PANEL:-}" ] && [ -n "${NODE_TOKEN:-}" ] && [ -n "${NODE_ID:-}" ] ||
    die "请从面板复制参数" "面板后台 → 节点 → 配置 → 自动部署，生成命令后，把里面的三个参数用在这里：" \
      "bash $0 node --panel-url 面板网址 --token 令牌 --node 节点编号"
  check_system
  detect_region
  install_docker
  step "安装 Wings"
  pull "$WINGS_IMAGE"
  # 直接使用官方镜像里的程序，免得从 GitHub 下载。
  local container
  container=$(docker create "$WINGS_IMAGE")
  docker cp -q "$container:/usr/bin/wings" /usr/local/bin/wings
  quiet docker rm "$container"
  chmod 755 /usr/local/bin/wings
  mkdir -p /etc/pterodactyl
  local output
  if ! output=$(cd /etc/pterodactyl && /usr/local/bin/wings configure --panel-url "$NODE_PANEL" --token "$NODE_TOKEN" --node "$NODE_ID" --override 2>&1); then
    echo "$output" >>"$LOG"
    grep . <<<"$output" | sed 's/^/  /' >&2
    die "连接面板失败，请确认网址、令牌和节点编号正确"
  fi
  [ "$REGION" = cn ] && sed -i -E 's/^( *- )"?1\.1\.1\.1"?$/\1223.5.5.5/; s/^( *- )"?1\.0\.0\.1"?$/\1119.29.29.29/' /etc/pterodactyl/config.yml
  cat >/etc/systemd/system/wings.service <<'EOF'
[Unit]
Description=Pterodactyl Wings
After=docker.service network-online.target
Requires=docker.service
PartOf=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096
ExecStart=/usr/local/bin/wings
Restart=on-failure
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
  quiet systemctl daemon-reload
  quiet systemctl enable wings
  quiet systemctl restart wings
  sleep 5
  systemctl is-active -q wings || { journalctl -u wings -n 15 --no-pager >&2; die "Wings 没有正常启动"; }
  ok "Wings 已启动，请在面板的节点列表确认显示为在线"
  note "记得在安全组放行节点端口（默认 8080）、2022 和游戏端口。面板使用 https 时，节点也需要域名和证书。"
}

usage() {
  cat <<EOF
翼龙面板pro 一键部署

用法：bash install.sh [命令] [选项]

命令
  install      安装面板，并把这台机器作为节点（默认）
  node         只安装 Wings，把这台机器加入已有的面板
  update       备份后更新到最新版本
  backup       备份面板数据
  restore 目录 从备份恢复
  password     重设用户密码
  billing      启用 WHMCS 等计费系统的对接扩展
  status       查看运行状态
  logs [服务]  查看日志，服务可以是 panel、wings、database、cache
  restart      重启，修改 .env 后用它生效
  uninstall    卸载，数据会保留

安装选项（都不填时会逐项询问）
  --url 网址           面板网址，例如 http://1.2.3.4:8000 或 https://panel.example.com
  --email 邮箱         https 网址自动申请证书使用的邮箱
  --proxy              由宝塔、1Panel 或 nginx 转发，面板只监听本机
  --port 端口          和 --proxy 一起用，面板监听的本机端口，默认 8800
  --admin-user 名称    管理员用户名，默认 admin
  --admin-email 邮箱   管理员邮箱
  --game-ports 端口    分给游戏服务器的端口，默认 25565-25600
  --yes                不询问，没有填写的选项使用默认值

环境变量
  ADMIN_PASSWORD       管理员密码，默认随机生成
  PRO_REGION           cn 使用国内镜像，global 使用官方源，默认自动判断
EOF
}

# 日常维护还要用到这个脚本，所以必须是一个文件，不能用 curl | bash 直接运行。
[ -f "$0" ] || die "请先把脚本保存成文件再运行" "curl -fsSL 脚本网址 -o install.sh && bash install.sh"

COMMAND=install
case "${1:-}" in
  '' | --*) ;;
  *) COMMAND=$1; shift ;;
esac
GAME_PORTS=25565-25600
ARGUMENTS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --yes | --proxy | --help) ;;
    --*) [ $# -ge 2 ] || die "$1 需要填写内容" ;;
  esac
  case "$1" in
    --url) URL=$2; shift ;;
    --email) EMAIL=$2; shift ;;
    --port) PORT=$2; shift ;;
    --proxy) PROXY=1 ;;
    --admin-user) ADMIN_USER=$2; shift ;;
    --admin-email) ADMIN_EMAIL=$2; shift ;;
    --game-ports) GAME_PORTS=$2; shift ;;
    --panel-url) NODE_PANEL=$2; shift ;;
    --token) NODE_TOKEN=$2; shift ;;
    --node) NODE_ID=$2; shift ;;
    --yes) ASSUME_YES=1 ;;
    --help) COMMAND=help ;;
    --*) die "不认识的选项：$1" "运行 bash $0 help 查看用法" ;;
    *) ARGUMENTS+=("$1") ;;
  esac
  shift
done
[[ $GAME_PORTS =~ ^[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*$ ]] || die "游戏端口不正确：$GAME_PORTS" "例如 25565-25600 或 25565,25570-25580"

case "$COMMAND" in
  install | node | update | backup | restore | password | billing | uninstall) "command_$COMMAND" ;;
  status) need_installed; compose ps ;;
  logs) need_installed; compose logs --tail 200 -f "${ARGUMENTS[@]}" ;;
  restart) need_installed; compose up -d --wait panel && compose up -d && compose restart wings ;;
  help) usage ;;
  *) die "不认识的命令：$COMMAND" "运行 bash $0 help 查看用法" ;;
esac
