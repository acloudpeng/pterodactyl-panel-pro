export interface CollectedText {
    start: number;
    end: number;
    kind: 'jsx' | 'attribute' | 'string' | 'template';
    key: string;
    uncertain: boolean;
    lead: string;
    trail: string;
    values: { start: number; end: number }[];
    line: number;
}

export function collect(source: string, fileName: string): CollectedText[];

export function isTranslatable(path: string): boolean;
