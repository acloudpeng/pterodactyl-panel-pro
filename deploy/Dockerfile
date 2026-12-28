# 发布用的面板镜像：在 panel/Dockerfile 构建出的镜像里加上计费系统对接扩展和安装脚本。
#   docker build -f deploy/Dockerfile --build-context deploy=deploy --build-arg PANEL=面板镜像 --build-arg IMAGE=发布后的镜像地址 billing
ARG PANEL
FROM ${PANEL}
COPY panel-extension /app/addons/billing-bridge
# install.sh update 从镜像里取出它来更新自己。
COPY --from=deploy install.sh /app/addons/install.sh
ARG IMAGE=
RUN [ -z "$IMAGE" ] || sed -i "s#ghcr.io/OWNER/pterodactyl-panel-pro#$IMAGE#" /app/addons/install.sh
