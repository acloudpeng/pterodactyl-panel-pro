/** @vitest-environment jsdom */
// 用真实的加载器测试译文请求：扩展的命名空间带有“::”，不能让它连累同一次请求里的面板译文。
import { beforeAll, expect, it, vi } from 'vitest';

const requested: URL[] = [];

beforeAll(() => {
    // 加载器在导入时就取走了 fetch，所以要在导入 @/i18n 之前替换。
    vi.stubGlobal('fetch', async (input: string) => {
        const url = new URL(input, 'http://panel.test');

        requested.push(url);
        // 和 LocaleController 一样，用空格分开多个语言和命名空间。
        const locales = url.searchParams.get('locale')!.split(' ');
        const namespaces = url.searchParams.get('namespace')!.split(' ');

        return new Response(
            JSON.stringify(
                Object.fromEntries(
                    locales.map((locale) => [
                        locale,
                        Object.fromEntries(namespaces.map((ns) => [ns, { probe: `${locale} ${ns}` }])),
                    ])
                )
            )
        );
    });
});

it('在同一次请求里加载面板和扩展的译文', async () => {
    const { default: i18n } = await import('@/i18n');

    await i18n.loadNamespaces('translation');
    requested.length = 0;

    await i18n.loadNamespaces(['strings', 'ext-notes::messages']);

    expect(requested).toHaveLength(1);
    expect(requested[0]!.pathname).toBe('/locales/locale.json');
    expect(requested[0]!.searchParams.get('namespace')).toBe('strings ext-notes::messages');
    expect(i18n.getFixedT('en', 'strings')('probe')).toBe('en strings');
    expect(i18n.getFixedT('en', 'ext-notes::messages')('probe', { nsSeparator: false })).toBe('en ext-notes::messages');
});

it('单独加载扩展的译文', async () => {
    const { default: i18n } = await import('@/i18n');

    requested.length = 0;

    await i18n.loadNamespaces('ext-other::messages');

    expect(requested).toHaveLength(1);
    expect(requested[0]!.searchParams.get('namespace')).toBe('ext-other::messages');
    expect(i18n.getResource('en', 'ext-other::messages', 'probe')).toBe('en ext-other::messages');
});
