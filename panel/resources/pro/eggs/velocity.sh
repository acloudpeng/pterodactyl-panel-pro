# 第一次启动前就要有监听地址这一行，面板才能把它改成分配的端口。
if [ ! -f velocity.toml ]; then
    unzip -p "$WORK/server.jar" default-velocity.toml > velocity.toml 2>/dev/null
    grep -q '^bind' velocity.toml || rm -f velocity.toml
fi
replace_jar "$WORK/server.jar"
finish "$TITLE"
