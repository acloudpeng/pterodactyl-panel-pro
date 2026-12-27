import { isChinese } from './translate';

/** 子用户权限的中文名称。接口只返回 control.start 这样的标识，扩展自己注册的权限没有译名时显示原标识。 */
const groups = new Map(
    Object.entries({
        control: '控制',
        user: '用户',
        file: '文件',
        backup: '备份',
        allocation: '端口',
        startup: '启动',
        database: '数据库',
        schedule: '计划任务',
        settings: '设置',
        activity: '活动',
    })
);

const actions = new Map(
    Object.entries({
        console: '发送命令',
        start: '启动',
        stop: '停止',
        restart: '重启',
        create: '创建',
        read: '查看',
        'read-content': '查看内容',
        update: '修改',
        delete: '删除',
        archive: '压缩与解压',
        sftp: 'SFTP',
        download: '下载',
        restore: '恢复',
        'docker-image': '更换 Docker 镜像',
        view_password: '查看密码',
        rename: '重命名',
        reinstall: '重装',
    })
);

export const permissionGroupName = (name: string): string => (isChinese ? (groups.get(name) ?? name) : name);

export const permissionName = (name: string): string => (isChinese ? (actions.get(name) ?? name) : name);
