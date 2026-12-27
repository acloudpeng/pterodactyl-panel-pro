# 仅供开发测试：在独立的 Docker 守护进程里运行真实的 Wings，不接触宿主机的 Docker。
ARG HUB=docker.io/library
ARG GHCR=ghcr.io
FROM ${GHCR}/pterodactyl/wings:v1.13.6 AS wings
FROM ${HUB}/docker:28-dind
COPY --from=wings /usr/bin/wings /usr/local/bin/wings
COPY entrypoint.sh /usr/local/bin/dev-entrypoint.sh
ENTRYPOINT ["/bin/sh", "/usr/local/bin/dev-entrypoint.sh"]
