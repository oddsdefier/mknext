import { defineRule } from '@oxlint/plugins';

import type { ESTree } from '@oxlint/plugins';

function isNewDateWithoutArgs(node: ESTree.Node | null | undefined) {
  return (
    node?.type === 'NewExpression' &&
    node.callee.type === 'Identifier' &&
    node.callee.name === 'Date' &&
    node.arguments.length === 0
  );
}

function isNewDateToIsoStringCall(node: ESTree.Node | null | undefined) {
  return (
    node?.type === 'CallExpression' &&
    node.arguments.length === 0 &&
    node.callee.type === 'MemberExpression' &&
    !node.callee.computed &&
    node.callee.property.type === 'Identifier' &&
    node.callee.property.name === 'toISOString' &&
    isNewDateWithoutArgs(node.callee.object)
  );
}

function isNumericLiteral(node: ESTree.Node | null | undefined, expected: number) {
  return node?.type === 'Literal' && node.value === expected;
}

function isStringLiteral(node: ESTree.Node | null | undefined, expected: string) {
  return node?.type === 'Literal' && node.value === expected;
}

/** Disallow deriving today's business date via UTC `new Date().toISOString()`. */
export const noUtcTodaySliceRule = defineRule({
  meta: {
    type: 'problem',
    docs: {
      description:
        "Do not use UTC for today's local date.",
    },
    messages: {
      utcTodaySlice:
        "Use the intended time zone for today's date. toISOString() uses UTC.",
    },
    schema: [],
  },
  createOnce(context) {
    return {
      CallExpression(node) {
        if (
          node.callee.type === 'MemberExpression' &&
          !node.callee.computed &&
          node.callee.property.type === 'Identifier' &&
          (node.callee.property.name === 'slice' || node.callee.property.name === 'substring') &&
          node.arguments.length === 2 &&
          isNumericLiteral(node.arguments[0], 0) &&
          isNumericLiteral(node.arguments[1], 10) &&
          isNewDateToIsoStringCall(node.callee.object)
        ) {
          context.report({ node, messageId: 'utcTodaySlice' });
        }
      },
      MemberExpression(node) {
        if (
          node.computed &&
          isNumericLiteral(node.property, 0) &&
          node.object.type === 'CallExpression' &&
          node.object.arguments.length === 1 &&
          isStringLiteral(node.object.arguments[0], 'T') &&
          node.object.callee.type === 'MemberExpression' &&
          !node.object.callee.computed &&
          node.object.callee.property.type === 'Identifier' &&
          node.object.callee.property.name === 'split' &&
          isNewDateToIsoStringCall(node.object.callee.object)
        ) {
          context.report({ node, messageId: 'utcTodaySlice' });
        }
      },
    };
  },
});
