/**
 * 用 resources/pro/eggs 里的脚本生成 Minecraft 预设：database/Seeders/eggs/pro/*.json。
 *
 *   node scripts/pro/build-eggs.mjs           重新生成
 *   node scripts/pro/build-eggs.mjs --check   只检查生成的文件是不是最新的
 */
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../..', import.meta.url));
const sources = `${root}resources/pro/eggs/`;
const target = `${root}database/Seeders/eggs/pro/`;

const variable = (env_variable, name, default_value, rules, description, options = {}) => ({
    name,
    description,
    env_variable,
    default_value,
    user_viewable: true,
    user_editable: true,
    ...options,
    rules,
    field_type: 'text',
});

const VERSION_RULES = 'required|string|max:20|regex:/^[\\w.-]+$/';
const minecraftVersion = (env = 'MINECRAFT_VERSION', note = '填 latest 使用最新版本，或填具体版本，例如 1.21.8。') =>
    variable(env, 'Minecraft 版本', 'latest', VERSION_RULES, `${note}修改后到“设置”里重新安装服务器才会生效。`);
const jarFile = variable(
    'SERVER_JARFILE',
    '服务端文件名',
    'server.jar',
    'required|regex:/^([\\w\\d._-]+)(\\.jar)$/',
    '启动服务器使用的 jar 文件名，一般不需要修改。'
);
const buildNumber = variable(
    'BUILD_NUMBER',
    '构建号',
    'latest',
    'required|string|max:20',
    '填 latest 使用最新构建，或填具体数字。没有这个构建时会使用最新构建。'
);
const downloadPath = variable(
    'DL_PATH',
    '自定义下载地址',
    '',
    'nullable|url|max:500',
    '填写后从这个地址下载服务端，不再使用镜像。用户看不到这一项。',
    { user_viewable: false, user_editable: false }
);
const pluginLibraries = variable(
    'PAPER_DEFAULT_CENTRAL_REPOSITORY',
    '插件依赖下载源',
    'https://maven.aliyun.com/repository/public',
    'required|url|max:200',
    '有些插件启动时要下载依赖。默认的来源在国内打不开，所以换成阿里云镜像。'
);

const properties = {
    'server.properties': {
        parser: 'properties',
        find: {
            'server-ip': '0.0.0.0',
            'server-port': '{{server.build.default.port}}',
            'query.port': '{{server.build.default.port}}',
        },
    },
};
const server = { files: properties, done: ')! For help, type ', stop: 'stop' };

// 堆的上限按服务器的内存写明。官方预设只用 MaxRAMPercentage，而 Java 8 的镜像认不出容器的内存上限，
// 会按整台机器的内存分配，最后因为超限被系统结束。内存不限（0）时不能写 -Xmx0M，才用百分比。
const HEAP = '$( [[ {{SERVER_MEMORY}} -gt 0 ]] && printf %s "-Xmx{{SERVER_MEMORY}}M" || printf %s "-XX:MaxRAMPercentage=95.0" )';
const JAVA = `java -Xms128M ${HEAP} -Dterminal.jline=false -Dterminal.ansi=true`;
const JAR = `${JAVA} -jar {{SERVER_JARFILE}}`;
const FORGE = `${JAVA} $( [[  ! -f unix_args.txt ]] && printf %s "-jar {{SERVER_JARFILE}}" || printf %s "@unix_args.txt" )`;
const JAVA_VERSIONS = [25, 21, 17, 16, 11, 8];

const eggs = {
    paper: {
        name: 'Paper',
        description: '最常用的插件服核心，性能好，兼容 Bukkit 和 Spigot 插件。',
        scripts: ['paper', 'paper-server'],
        settings: { PROJECT: 'paper', CORE: 'Paper' },
        variables: [minecraftVersion(), buildNumber, jarFile, pluginLibraries, downloadPath],
    },
    purpur: {
        name: 'Purpur',
        description: '基于 Paper 的插件服核心，增加了大量可以调整的玩法设置。',
        scripts: ['paper', 'paper-server'],
        settings: { PROJECT: 'purpur', CORE: 'Purpur' },
        variables: [minecraftVersion(), buildNumber, jarFile, pluginLibraries, downloadPath],
    },
    folia: {
        name: 'Folia',
        description: 'Paper 的多线程版本，适合人数很多、玩家分散的服务器。只能使用声明支持 Folia 的插件。',
        scripts: ['paper', 'paper-server'],
        settings: { PROJECT: 'folia', CORE: 'Folia' },
        variables: [minecraftVersion(), buildNumber, jarFile, pluginLibraries, downloadPath],
    },
    vanilla: {
        name: '原版 Minecraft',
        title: '原版 Minecraft',
        description: 'Mojang 官方的 Java 版服务端，不支持插件和模组。',
        scripts: ['vanilla'],
        variables: [
            minecraftVersion('VANILLA_VERSION', '填 latest 使用最新正式版，填 snapshot 使用最新快照版，或填具体版本，例如 1.21.8。'),
            jarFile,
        ],
    },
    fabric: {
        name: 'Fabric',
        description: '轻量的模组服，支持 1.14 及以上版本。模组放在 mods 文件夹，多数模组还需要 Fabric API。',
        scripts: ['fabric'],
        variables: [
            minecraftVersion(),
            variable('LOADER_VERSION', 'Fabric 版本', 'latest', VERSION_RULES, '填 latest 使用最新的 Fabric 加载器，或填具体版本。'),
            jarFile,
        ],
    },
    forge: {
        name: 'Forge',
        description: '老牌的模组服，模组数量最多。模组放在 mods 文件夹。',
        scripts: ['forge'],
        settings: { KIND: 'forge' },
        startup: FORGE,
        variables: [
            minecraftVersion('MC_VERSION'),
            variable(
                'BUILD_TYPE',
                '构建类型',
                'recommended',
                'required|string|in:recommended,latest',
                'recommended 使用推荐版，没有推荐版时使用最新版；latest 使用最新版。'
            ),
            variable(
                'LOADER_VERSION',
                'Forge 版本',
                '',
                'nullable|string|max:40|regex:/^[\\w.-]+$/',
                '留空时按构建类型自动选择。也可以填具体版本，例如 47.4.0 或 1.20.1-47.4.0。'
            ),
            jarFile,
        ],
    },
    neoforge: {
        name: 'NeoForge',
        description: '从 Forge 分出来的模组服，新版本模组大多支持它。支持 1.20.2 及以上版本，模组放在 mods 文件夹。',
        scripts: ['forge'],
        settings: { KIND: 'neoforge' },
        startup: FORGE,
        variables: [
            minecraftVersion('MC_VERSION'),
            variable(
                'LOADER_VERSION',
                'NeoForge 版本',
                '',
                'nullable|string|max:40|regex:/^[\\w.-]+$/',
                '留空使用最新版，优先选正式版。也可以填具体版本，例如 21.1.200。'
            ),
            jarFile,
        ],
    },
    arclight: {
        name: 'Arclight 混合端',
        title: 'Arclight',
        description: '同时支持模组和 Bukkit 插件的混合端。模组放在 mods 文件夹，插件放在 plugins 文件夹。第一次启动需要几分钟。',
        scripts: ['arclight'],
        variables: [
            minecraftVersion(),
            variable(
                'MOD_LOADER',
                '模组加载器',
                'neoforge',
                'required|string|in:neoforge,forge,fabric',
                '可以填 neoforge、forge 或 fabric，要和模组一致。1.20.1 及更早的版本只有 forge。'
            ),
            jarFile,
        ],
    },
    velocity: {
        name: 'Velocity 代理',
        title: 'Velocity',
        description: '现代的群组服代理，把多个子服连在一起。子服地址在 velocity.toml 里设置。',
        scripts: ['paper', 'velocity'],
        settings: { PROJECT: 'velocity', CORE: 'Velocity' },
        features: ['java_version', 'pid_limit'],
        startup: `${JAVA} -jar {{SERVER_JARFILE}}`,
        config: {
            files: {
                'velocity.toml': {
                    parser: 'file',
                    find: { 'bind =': 'bind = "0.0.0.0:{{server.build.default.port}}"' },
                },
            },
            done: 'Done (',
            stop: 'end',
        },
        variables: [
            {
                ...minecraftVersion(),
                name: 'Velocity 版本',
                description: '填 latest 使用最新版本，或填具体版本，例如 3.4.0。修改后到“设置”里重新安装服务器才会生效。',
            },
            buildNumber,
            { ...jarFile, default_value: 'velocity.jar' },
        ],
    },
    bungeecord: {
        name: 'BungeeCord 代理',
        title: 'BungeeCord',
        description: '经典的群组服代理，把多个子服连在一起。子服地址在 config.yml 里设置。新服建议使用 Velocity。',
        scripts: ['bungeecord'],
        features: ['java_version', 'pid_limit'],
        config: {
            files: {
                'config.yml': {
                    parser: 'yaml',
                    find: {
                        'listeners[0].query_port': '{{server.build.default.port}}',
                        'listeners[0].host': '0.0.0.0:{{server.build.default.port}}',
                        'servers.*.address': {
                            'regex:^(127\\.0\\.0\\.1|localhost)(:\\d{1,5})?$': '{{config.docker.interface}}$2',
                        },
                    },
                },
            },
            done: 'Listening on ',
            stop: 'end',
        },
        variables: [
            variable('BUNGEE_VERSION', '构建号', 'latest', 'required|string|max:20', '填 latest 使用最新构建，或填具体数字。'),
            { ...jarFile, default_value: 'bungeecord.jar' },
        ],
    },
};

const read = (name) => readFileSync(`${sources}${name}.sh`, 'utf8').trim();

function build({ name, title = name, description, scripts, settings = {}, startup = JAR, config = server, features, variables }) {
    const header = [
        '#!/bin/ash',
        `# ${name}安装脚本，由翼龙面板pro 的 resources/pro/eggs 生成。`,
        '# 先从国内镜像下载，失败时换官方源，每个文件都检查完整性。',
        '# 国内镜像：FastMirror 无极镜像（www.fastmirror.net）、BMCLAPI（bmclapi2.bangbang93.com）',
        '',
        ...Object.entries({ TITLE: title, ...settings }).map(([key, value]) => `${key}='${value}'`),
    ];
    const start = ['say "下载源：FastMirror 无极镜像、BMCLAPI，备用官方源"', 'say ""'];

    return {
        meta: { version: 'PTDL_v2', update_url: null },
        name,
        author: 'eggs@pterodactyl-panel-pro.invalid',
        description,
        features: features ?? ['eula', 'java_version', 'pid_limit'],
        docker_images: Object.fromEntries(JAVA_VERSIONS.map((v) => [`Java ${v}`, `ghcr.io/pterodactyl/yolks:java_${v}`])),
        file_denylist: [],
        startup,
        config: {
            files: JSON.stringify(config.files, null, 4),
            startup: JSON.stringify({ done: config.done }, null, 4),
            logs: '{}',
            stop: config.stop,
        },
        scripts: {
            installation: {
                script: [header.join('\n'), read('lib'), start.join('\n'), ...scripts.map(read)].join('\n\n') + '\n',
                container: 'ghcr.io/pterodactyl/installers:alpine',
                entrypoint: 'ash',
            },
        },
        variables,
    };
}

const files = new Map(
    Object.entries(eggs).map(([key, egg]) => [`egg-${key}.json`, JSON.stringify(build(egg), null, 4) + '\n'])
);
const existing = existsSync(target) ? readdirSync(target) : [];
const removed = existing.filter((name) => !files.has(name));
const changed = [...files].filter(([name, text]) => !existing.includes(name) || readFileSync(target + name, 'utf8') !== text);

if (process.argv.includes('--check')) {
    const outdated = [...changed.map(([name]) => name), ...removed];
    if (outdated.length > 0) {
        console.error(`这些预设不是最新的：${outdated.join('、')}\n请运行 node scripts/pro/build-eggs.mjs`);
        process.exit(1);
    }
    console.log(`${files.size} 个预设都是最新的。`);
} else {
    mkdirSync(target, { recursive: true });
    removed.forEach((name) => rmSync(target + name));
    changed.forEach(([name, text]) => writeFileSync(target + name, text));
    console.log(`共 ${files.size} 个预设，更新 ${changed.length} 个，删除 ${removed.length} 个。`);
}
