#!/bin/sh
set -eu
rm -f /var/run/docker.pid
dockerd-entrypoint.sh dockerd >/var/log/dockerd.log 2>&1 &
until docker info >/dev/null 2>&1; do sleep 1; done
until [ -s /etc/pterodactyl/config.yml ]; do sleep 1; done
exec wings --debug
