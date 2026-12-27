/**
 * 构建时把界面文案换成查词典的调用，例如 <p>Server ID</p> 变成 <p>{t('Server ID')}</p>。
 * 只替换词典里有的文案，其余保持英文。源码本身不改动。
 */
import MagicString from 'magic-string';
import { readFileSync } from 'node:fs';
import { collect, isTranslatable } from './collect.mjs';

const RUNTIME = '@/pro/translate';

export function translatePlugin(dictionaryPath, sourceRoot) {
    let dictionary;

    return {
        name: 'pro-translate',
        enforce: 'pre',
        buildStart() {
            this.addWatchFile(dictionaryPath);
            dictionary = JSON.parse(readFileSync(dictionaryPath, 'utf8'));
        },
        transform(source, id) {
            const path = id.split('?')[0];
            if (!isTranslatable(path)) return null;

            const file = path.slice(sourceRoot.length);
            const overrides = dictionary.files[file] ?? {};
            const items = collect(source, path)
                // 按文件指定的译文用“文件名::原文”作为键，和通用译文分开。
                .map((item) => ({ ...item, lookup: Object.hasOwn(overrides, item.key) ? `${file}::${item.key}` : item.key }))
                .filter((item) => item.lookup !== item.key || (!item.uncertain && Object.hasOwn(dictionary.strings, item.key)));
            if (items.length === 0) return null;

            // 模板的占位符里可能还有别的文案，所以取值部分要递归处理。
            const outermost = (start, end) => {
                const inside = items.filter((item) => item.start >= start && item.end <= end);

                return inside.filter((item) => !inside.some((o) => o !== item && o.start <= item.start && o.end >= item.end));
            };
            const render = (start, end) => {
                let result = '';
                let position = start;
                for (const item of outermost(start, end)) {
                    result += source.slice(position, item.start) + replacement(item);
                    position = item.end;
                }

                return result + source.slice(position, end);
            };
            const replacement = (item) => {
                const values = item.values.map((value) => render(value.start, value.end));
                const call = `__t(${[JSON.stringify(item.lookup), ...values].join(', ')})`;
                const text = [item.lead && JSON.stringify(item.lead), call, item.trail && JSON.stringify(item.trail)]
                    .filter(Boolean)
                    .join(' + ');

                return item.kind === 'jsx' || item.kind === 'attribute' ? `{${text}}` : `(${text})`;
            };

            const code = new MagicString(source);
            for (const item of outermost(0, source.length)) {
                code.overwrite(item.start, item.end, replacement(item));
            }
            code.prepend(`import { t as __t } from '${RUNTIME}';\n`);

            return { code: code.toString(), map: code.generateMap({ hires: true, source: id }) };
        },
    };
}
