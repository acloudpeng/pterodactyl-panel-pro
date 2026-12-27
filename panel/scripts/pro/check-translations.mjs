/**
 * 合并官方更新后运行：node scripts/pro/check-translations.mjs
 *
 * 列出还没有译文的新文案，和官方已经删掉、可以清理的旧译文。
 * 确认不需要翻译的文案（组件名、示例数据等）记录在 untranslated.json，用 --accept 更新。
 */
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { collect, isTranslatable } from './collect.mjs';

const root = fileURLToPath(new URL('../../resources/scripts/', import.meta.url));
const ignoredPath = fileURLToPath(new URL('./untranslated.json', import.meta.url));
const dictionary = JSON.parse(readFileSync(join(root, 'pro/zh.json'), 'utf8'));

const files = readdirSync(root, { recursive: true, encoding: 'utf8' })
    .map((file) => file.replaceAll('\\', '/'))
    .filter((file) => isTranslatable(`/resources/scripts/${file}`));

const used = new Set();
const missing = new Map();
for (const file of files) {
    const overrides = dictionary.files[file] ?? {};
    for (const item of collect(readFileSync(join(root, file), 'utf8'), file)) {
        used.add(item.key);
        // 像句子的才算文案：大写开头，或者包含空格。
        if (item.uncertain || !/^[A-Z]| /.test(item.key) || !/[A-Za-z]{2,}/.test(item.key.replaceAll('{}', ''))) continue;
        if (!Object.hasOwn(overrides, item.key) && !Object.hasOwn(dictionary.strings, item.key)) {
            missing.set(item.key, missing.get(item.key) ?? `${file}:${item.line}`);
        }
    }
}

if (process.argv.includes('--accept')) {
    writeFileSync(ignoredPath, JSON.stringify([...missing.keys()].sort(), null, 4) + '\n');
    console.log(`已记录 ${missing.size} 条不需要翻译的文案。`);
    process.exit(0);
}

const ignored = new Set(JSON.parse(readFileSync(ignoredPath, 'utf8')));
const fresh = [...missing].filter(([key]) => !ignored.has(key));
const stale = Object.keys(dictionary.strings).filter((key) => !used.has(key));

for (const [key, location] of fresh) console.log(`缺少译文  ${location}  ${JSON.stringify(key)}`);
for (const key of stale) console.log(`不再使用  ${JSON.stringify(key)}`);
console.log(`缺少译文 ${fresh.length} 条，不再使用 ${stale.length} 条。`);
process.exit(fresh.length > 0 ? 1 : 0);
