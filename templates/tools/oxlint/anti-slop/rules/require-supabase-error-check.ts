import { defineRule } from '@oxlint/plugins';

import type { ESTree } from '@oxlint/plugins';

const SUPABASE_AUTH_METHODS = new Set([
  'exchangeCodeForSession',
  'getClaims',
  'getSession',
  'getUser',
  'resetPasswordForEmail',
  'signInWithOAuth',
  'signInWithOtp',
  'signInWithPassword',
  'signOut',
  'signUp',
  'updateUser',
  'verifyOtp',
]);

function getMemberName(node: ESTree.MemberExpression): string | null {
  if (!node.computed && node.property.type === 'Identifier') return node.property.name;
  if (node.computed && node.property.type === 'Literal' && typeof node.property.value === 'string') {
    return node.property.value;
  }
  return null;
}

function isSupabaseQueryChain(expr: ESTree.Expression | null | undefined): boolean {
  let current: ESTree.Expression | ESTree.Super | null | undefined = expr;
  while (current) {
    if (current.type === 'ChainExpression') {
      current = current.expression;
      continue;
    }
    if (current.type !== 'CallExpression') return false;
    const callee: ESTree.Expression | ESTree.Super = current.callee;
    if (callee.type !== 'MemberExpression') return false;
    const name = getMemberName(callee);
    if ((name === 'from' || name === 'rpc') && current.arguments.length >= 1) {
      const firstArg = current.arguments[0];
      if (firstArg?.type === 'Literal' && typeof firstArg.value === 'string') {
        return true;
      }
    }
    if (name !== null && SUPABASE_AUTH_METHODS.has(name)) {
      if (callee.object.type === 'MemberExpression' && getMemberName(callee.object) === 'auth') {
        return true;
      }
    }
    current = callee.object;
  }
  return false;
}

function destructuresError(pattern: ESTree.ObjectPattern): boolean {
  return pattern.properties.some((prop) => {
    if (prop.type === 'RestElement') return true;
    if (prop.type !== 'Property') return false;
    if (!prop.computed && prop.key.type === 'Identifier') return prop.key.name === 'error';
    return prop.key.type === 'Literal' && prop.key.value === 'error';
  });
}

/** Require checking the returned `error` property on awaited Supabase calls. */
export const requireSupabaseErrorCheckRule = defineRule({
  meta: {
    type: 'problem',
    docs: {
      description:
        'Require inspecting the returned error field from awaited Supabase database, storage, RPC, and auth calls.',
    },
    messages: {
      ignoredSupabaseResult:
        'Supabase calls return `{ data, error }` instead of throwing. Capture and check `error`.',
      missingSupabaseErrorDestructure:
        'Destructure and handle `error` from this Supabase call instead of reading only `data`.',
    },
    schema: [],
  },
  createOnce(context) {
    return {
      AwaitExpression(node) {
        if (!isSupabaseQueryChain(node.argument)) return;
        const parent = node.parent;
        if (!parent) return;
        if (parent.type === 'ExpressionStatement') {
          context.report({ node, messageId: 'ignoredSupabaseResult' });
          return;
        }
        if (
          parent.type === 'VariableDeclarator' &&
          parent.init === node &&
          parent.id.type === 'ObjectPattern' &&
          !destructuresError(parent.id)
        ) {
          context.report({ node: parent.id, messageId: 'missingSupabaseErrorDestructure' });
        }
      },
    };
  },
});
