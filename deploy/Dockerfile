# 发布用的面板镜像：在 panel/Dockerfile 构建出的镜像里加上计费系统对接扩展。
#   docker build -f deploy/Dockerfile --build-arg PANEL=面板镜像 billing
ARG PANEL
FROM ${PANEL}
COPY panel-extension /app/addons/billing-bridge
