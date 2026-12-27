/**
 * 找出源码里给人看的英文文案。构建插件和提取工具共用，保证两边识别的范围一致。
 *
 * 官方界面的文案直接写在组件里。这里只识别位置和内容，不修改源码，
 * 所以合并官方更新时不会因为翻译产生冲突。
 */
import ts from 'typescript';

const ENTITIES = {
    amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: '\u00a0', copy: '©', reg: '®',
    mdash: '—', ndash: '–', hellip: '…', rsquo: '’', lsquo: '‘', ldquo: '“', rdquo: '”', middot: '·', times: '×',
};

const decode = (text) =>
    text.replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, (match, name) => {
        if (name[0] === '#') {
            return String.fromCodePoint(name[1].toLowerCase() === 'x' ? parseInt(name.slice(2), 16) : +name.slice(1));
        }

        return ENTITIES[name] ?? match;
    });

/** JSX 规则：去掉换行两侧的空白，非空行之间用一个空格连接。 */
const cookJsxText = (raw) => {
    const lines = raw.split(/\r\n|\n|\r/);

    return decode(
        lines
            .map((line, index) => {
                let result = line.replace(/\t/g, ' ');
                if (index > 0) result = result.replace(/^ +/, '');
                if (index < lines.length - 1) result = result.replace(/ +$/, '');

                return result;
            })
            .filter((line) => line !== '')
            .join(' ')
    );
};

/** 这些属性的值不会显示给用户。 */
const SKIP_ATTRIBUTES =
    /^(class|className|.*ClassName|id|key|name|type|to|href|src|rel|target|role|variant|size|color|icon|style|d|viewBox|fill|stroke.*|xmlns|htmlFor|autoComplete|method|value|side|align|mode|as|slot|view|part|area|path|parent|kind|tone|intent|inputMode|pattern|accept|data-.*|aria-(?!label$|description$|placeholder$|valuetext$).*)$/;

/** 这些函数的参数不是文案。 */
const SKIP_CALLS =
    /^(useSkin|replaceable|lazyView|cn|cva|clsx|cx|twMerge|require|querySelector(All)?|getElementById|addEventListener|removeEventListener|createElement|setAttribute|getAttribute|removeAttribute|getItem|setItem|removeItem|startsWith|endsWith|includes|indexOf|split|join|replace|replaceAll|match|test|matchMedia|getPropertyValue|setProperty|useTranslation|Error|TypeError|RangeError|RegExp|URL|Symbol|warn|error|log|debug|info|invariant|assert|getQueryKey)$/;

const calleeName = (node) => {
    const callee = node.expression;

    if (ts.isIdentifier(callee)) return callee.text;
    if (ts.isPropertyAccessExpression(callee)) {
        // toast.error()、toast.info() 的参数是给用户看的，console.error() 不是。
        if (ts.isIdentifier(callee.expression) && callee.expression.text === 'toast') return 'toast';

        return callee.name.text;
    }

    return '';
};

/** 语法上不能换成函数调用的位置，任何情况下都不处理。 */
const isSyntax = (node) => {
    const parent = node.parent;

    return (
        ts.isImportDeclaration(parent) ||
        ts.isExportDeclaration(parent) ||
        ts.isExternalModuleReference(parent) ||
        ts.isLiteralTypeNode(parent) ||
        ts.isCaseClause(parent) ||
        ts.isElementAccessExpression(parent) ||
        ts.isEnumMember(parent) ||
        ts.isTaggedTemplateExpression(parent) ||
        (ts.isPropertyAssignment(parent) && parent.name === node)
    );
};

const isCode = (node) => {
    const parent = node.parent;

    if (
        ts.isBinaryExpression(parent) &&
        [
            ts.SyntaxKind.EqualsEqualsEqualsToken,
            ts.SyntaxKind.ExclamationEqualsEqualsToken,
            ts.SyntaxKind.EqualsEqualsToken,
            ts.SyntaxKind.ExclamationEqualsToken,
            ts.SyntaxKind.InKeyword,
        ].includes(parent.operatorToken.kind)
    ) {
        return true;
    }

    // 组件的 displayName 只用于调试。
    if (ts.isBinaryExpression(parent) && /displayName$/.test(parent.left.getText())) return true;

    for (let current = node, up = parent; up; current = up, up = up.parent) {
        if (ts.isTypeNode(up)) return true;
        if (ts.isJsxAttribute(up)) return SKIP_ATTRIBUTES.test(up.name.getText());
        if ((ts.isCallExpression(up) || ts.isNewExpression(up)) && up.expression !== current) {
            return SKIP_CALLS.test(calleeName(up));
        }
        // label、title 之类的键一定是文案，不受外层变量名影响。
        if (ts.isPropertyAssignment(up) && VISIBLE_NAMES.test(up.name.getText().replace(/['"]/g, ''))) return false;
        if (ts.isPropertyAssignment(up) && SKIP_ATTRIBUTES.test(up.name.getText().replace(/['"]/g, ''))) {
            // name、value 之类的键有时存的是文案，只有内容不像句子时才跳过。
            return !/[a-z] [a-z]/i.test(node.text ?? '');
        }
        if (ts.isVariableDeclaration(up)) return /class|style|selector/i.test(up.name.getText());
        if (ts.isFunctionLike(up) || ts.isBlock(up) || ts.isJsxElement(up) || ts.isJsxExpression(up)) {
            if (!ts.isJsxExpression(up) || !ts.isJsxAttribute(up.parent)) return false;
        }
    }

    return false;
};

/** 小写单词同时可能是程序里的标识符，只有出现在这些位置才当作文案。 */
const VISIBLE_NAMES = /^(itemLabel|noun|label|title|description|placeholder|content|unit|verb|pastTense)$/;

const isVisibleWord = (node) => {
    const parent = node.parent;

    if (ts.isJsxAttribute(parent) || ts.isPropertyAssignment(parent) || ts.isBindingElement(parent)) {
        return VISIBLE_NAMES.test(parent.name.getText().replace(/['"]/g, ''));
    }
    if (ts.isCallExpression(parent)) {
        const name = calleeName(parent);

        return (
            (name === 'resourceMutationMessages' && parent.arguments[0] === node) ||
            (name === 'countLabel' && parent.arguments[1] === node)
        );
    }
    if (ts.isConditionalExpression(parent) && parent.condition !== node) {
        const outer = parent.parent;

        return ts.isTemplateSpan(outer) || (ts.isJsxExpression(outer) && !ts.isJsxAttribute(outer.parent));
    }

    return false;
};

const LETTERS = /[A-Za-z]{2,}/;

/**
 * @returns {{ start: number, end: number, kind: 'jsx' | 'attribute' | 'string' | 'template', key: string,
 *   lead: string, trail: string, values: { start: number, end: number }[], line: number }[]}
 */
export function collect(source, fileName) {
    const file = ts.createSourceFile(
        fileName, source, ts.ScriptTarget.Latest, true,
        fileName.endsWith('x') ? ts.ScriptKind.TSX : ts.ScriptKind.TS
    );
    const found = [];
    /** uncertain：按规则不像文案，只有词典按文件明确指定时才翻译。 */
    const add = (node, kind, text, uncertain, values = []) => {
        const key = text.trim();
        if (key === '') return;
        found.push({
            // JsxText 的起点要包含前面的空白，替换时才不会多出或丢掉空格。
            start: kind === 'jsx' ? node.getFullStart() : node.getStart(file),
            end: node.getEnd(),
            kind,
            key,
            uncertain,
            lead: text.slice(0, text.length - text.trimStart().length),
            trail: text.slice(text.trimEnd().length),
            values,
            line: file.getLineAndCharacterOfPosition(node.getStart(file)).line + 1,
        });
    };

    const visit = (node) => {
        if (ts.isJsxText(node)) {
            const text = cookJsxText(node.text);
            add(node, 'jsx', text, !LETTERS.test(text));
        } else if (ts.isStringLiteral(node) || ts.isNoSubstitutionTemplateLiteral(node)) {
            if (!isSyntax(node)) {
                const word = /^[a-z.]+$/.test(node.text.trim());
                add(
                    node,
                    ts.isJsxAttribute(node.parent) ? 'attribute' : 'string',
                    node.text,
                    !LETTERS.test(node.text) || isCode(node) || (word && !isVisibleWord(node))
                );
            }
        } else if (ts.isTemplateExpression(node) && !isSyntax(node)) {
            add(
                node,
                'template',
                node.head.text + node.templateSpans.map((span) => '{}' + span.literal.text).join(''),
                isCode(node),
                node.templateSpans.map((span) => ({ start: span.expression.getStart(file), end: span.expression.getEnd() }))
            );
        }
        ts.forEachChild(node, visit);
    };
    visit(file);

    return found;
}

/** 是否需要处理这个文件：测试、自动生成的接口代码和开发者工具不翻译。 */
export const isTranslatable = (path) =>
    /\/resources\/scripts\/.*\.tsx?$/.test(path) &&
    !/\.(spec|test)\.|\.d\.ts$|\/api\/generated\/|\/ext-runtime\/|\/pro\/|\/sdk\/testing|setup-tests/.test(path);
