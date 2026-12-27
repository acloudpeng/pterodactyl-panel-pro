import { describe, expect, it, vi } from 'vitest';
import { collect } from '../../../scripts/pro/collect.mjs';
import dictionary from './zh.json';

const keys = (source: string) =>
    collect(source, '/resources/scripts/example.tsx')
        .filter((item) => !item.uncertain)
        .map((item) => item.key);

describe('collect', () => {
    it('finds text shown to users', () => {
        expect(keys("const a = <p title='Server name'>Save changes</p>;")).toEqual(['Server name', 'Save changes']);
        expect(keys("const statusStyles = { online: { label: 'Online', className: 'bg-green' } };")).toEqual([
            'Online',
        ]);
        expect(keys('toast.error(`Unable to upload ${name}`);')).toEqual(['Unable to upload {}']);
    });

    it('leaves identifiers alone', () => {
        // 这些字符串是程序标识符，翻译后界面会报错。
        expect(keys("const ui = useSkin('Avatar', {});")).toEqual([]);
        expect(keys("const Avatar = replaceable('Avatar', CoreAvatar);")).toEqual([]);
        expect(keys("const views = { 'page.dashboard': lazyView(dashboard, 'Dashboard') };")).toEqual([]);
        expect(keys("if (status === 'Active') { console.error('Failed to load'); }")).toEqual([]);
        expect(keys("const a = <div className='flex items-center' data-part='Header' />;")).toEqual([]);
        expect(keys("useQuery({ queryKey: ['servers', 'list'] });")).toEqual([]);
    });

    it('joins lines of JSX text the way React does', () => {
        expect(keys('const a = <p>\n    First line\n    second line <b>bold text</b>\n</p>;')).toEqual([
            'First line second line',
            'bold text',
        ]);
    });
});

describe('dictionary', () => {
    const entries = [dictionary.strings, ...Object.values(dictionary.files)].flatMap((group) => Object.entries(group));

    it('only refers to placeholders that exist', () => {
        const broken = entries.filter(([source, text]) => {
            const count = source.match(/\{\}/g)?.length ?? 0;
            const indexes = [...text.matchAll(/\{(\d+)(?::t)?\}/g)].map((match) => Number(match[1]));

            return (text.match(/\{\}/g)?.length ?? 0) > count || indexes.some((index) => index >= count);
        });

        expect(broken).toEqual([]);
    });
});

describe('t', () => {
    const load = async (language: string) => {
        vi.resetModules();
        vi.stubGlobal('window', { SiteConfiguration: { locale: language } });

        return import('./translate');
    };

    it('translates and fills placeholders in Chinese', async () => {
        const { t } = await load('zh');

        expect(t('Unable to upload {}', 'a.txt')).toBe('无法上传 a.txt');
        expect(t('{} of {} backups have been created for this server.', 1, 3)).toBe(
            '此服务器已创建 1 个备份，最多 3 个。'
        );
        expect(t('No such text')).toBe('No such text');
    });

    it('loads without a browser', async () => {
        vi.resetModules();
        vi.stubGlobal('window', undefined);
        const { t } = await import('./translate');

        expect(t('Unable to upload {}', 'a.txt')).toBe('Unable to upload a.txt');
    });

    it('keeps the original text in English', async () => {
        const { t } = await load('en');

        expect(t('Unable to upload {}', 'a.txt')).toBe('Unable to upload a.txt');
        expect(t('components/elements/table/PaginationFooter.tsx::of')).toBe('of');
    });
});
