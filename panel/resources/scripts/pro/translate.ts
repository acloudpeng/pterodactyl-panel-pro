import { getBootstrapSiteSettings, getBootstrapUser } from '@/bootstrap';
import dictionary from './zh.json';

/**
 * 当前页面使用的语言，加载时确定。很多文案在模块加载时就已求值，
 * 所以切换语言需要刷新页面，见 reloadForLanguage。
 * 扩展开发者会在 Node 里加载 SDK，那里没有 window，按英文处理。
 */
const language =
    globalThis.window === undefined ? 'en' : getBootstrapUser()?.language || getBootstrapSiteSettings()?.locale || 'en';

export const isChinese = language.startsWith('zh');

const strings: Record<string, string> = dictionary.strings;
const files: Record<string, Record<string, string>> = dictionary.files;

const lookup = (key: string): string | undefined => {
    const separator = key.indexOf('::');
    const file = separator > 0 ? files[key.slice(0, separator)] : undefined;

    return file ? file[key.slice(separator + 2)] : strings[key];
};

const original = (key: string): string => {
    const separator = key.indexOf('::');

    return separator > 0 && files[key.slice(0, separator)] ? key.slice(separator + 2) : key;
};

/**
 * 翻译一条界面文案，由构建插件自动调用。
 * 占位符：`{}` 按顺序取值，`{0}` 按序号取值，`{0:t}` 取值后再翻译。
 */
export function t(key: string, ...values: unknown[]): string {
    const text = (isChinese ? lookup(key) : undefined) ?? original(key);

    if (values.length === 0) {
        return text;
    }

    let next = 0;

    return text.replaceAll(/\{(\d*)(:t)?\}/g, (_match, index: string, translate?: string) => {
        const value = String(values[index === '' ? next++ : Number(index)] ?? '');

        return translate ? (strings[value] ?? value) : value;
    });
}

/** 当前用户的语言在中英文之间改变后（管理员在后台修改）刷新页面，让全部文案生效。 */
export function reloadForLanguage(next: string): void {
    if (next.startsWith('zh') !== isChinese) {
        window.location.reload();
    }
}
