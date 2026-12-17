import { defineRule } from '@oxlint/plugins';
import type { ESTree } from '@oxlint/plugins';

import {
  CODE_PROSE_EM_DASH_PATTERN,
  SHARED_AI_PROSE_PATTERNS,
} from '../ai-prose-patterns.mjs';

const IGNORED_LITERAL_PARENTS = new Set([
  'ImportDeclaration',
  'ExportNamedDeclaration',
  'ExportAllDeclaration',
  'TSExternalModuleReference',
  'TSLiteralType',
  'ImportExpression',
]);

type ProseMessageId =
  | 'curlyQuote'
  | 'proseEmDash'
  | 'decorativeEmoji'
  | 'aiVocabulary'
  | 'fillerLinkingVerb'
  | 'chatbotPhrase'
  | 'fillerPhrase'
  | 'corporateVerb';

type ProseCheck = {
  messageId: ProseMessageId;
  pattern: RegExp;
  requireWhitespace: boolean;
};

const PROSE_CHECKS: ReadonlyArray<ProseCheck> = [
  {
    messageId: 'proseEmDash',
    pattern: CODE_PROSE_EM_DASH_PATTERN,
    requireWhitespace: false,
  },
  ...SHARED_AI_PROSE_PATTERNS.map((entry) => ({
    messageId: entry.id as ProseMessageId,
    pattern: entry.pattern,
    requireWhitespace: entry.requireWhitespaceInCode,
  })),
];

/** Reject deterministic AI writing tells in string literals, template text, and JSX copy. */
export const noAiProseTellsRule = defineRule({
  meta: {
    type: 'suggestion',
    docs: {
      description:
        'Disallow deterministic unslop prose tells (curly quotes, prose em dashes, decorative emojis, AI vocabulary, and filler phrases) in copy and strings.',
    },
    messages: {
      curlyQuote: 'Use straight quotes instead of "{{match}}" (unslop rule 19).',
      proseEmDash: 'Replace the em dash in "{{match}}" with a period or comma (unslop rule 13).',
      decorativeEmoji: 'Remove decorative emoji "{{match}}" from prose (unslop rule 18).',
      aiVocabulary:
        'Replace AI vocabulary word "{{match}}" with a plain concrete word (unslop rule 7).',
      fillerLinkingVerb: 'Use "is" or "has" instead of "{{match}}" (unslop rule 8).',
      chatbotPhrase: 'Remove chatbot phrase "{{match}}" (unslop rule 20).',
      fillerPhrase: 'Cut filler phrase "{{match}}" (unslop rule 23).',
      corporateVerb: 'Use "use" instead of "{{match}}" (unslop rule 31).',
    },
  },
  createOnce(context) {
    const checkText = (node: ESTree.Node, text: string) => {
      if (!text) return;
      const hasWhitespace = /\s/u.test(text);
      for (const check of PROSE_CHECKS) {
        if (check.requireWhitespace && !hasWhitespace) continue;
        const match = check.pattern.exec(text);
        if (!match) continue;
        context.report({
          node,
          messageId: check.messageId,
          data: { match: match[0] },
        });
      }
    };

    return {
      Literal(node) {
        if (typeof node.value !== 'string') return;
        if (node.parent && IGNORED_LITERAL_PARENTS.has(node.parent.type)) return;
        checkText(node, node.value);
      },
      TemplateElement(node: ESTree.TemplateElement) {
        const text = node.value.cooked ?? node.value.raw;
        checkText(node, text);
      },
      JSXText(node: ESTree.JSXText) {
        checkText(node, node.value);
      },
    };
  },
});
