import { defineRule } from '@oxlint/plugins';

import type { ESTree } from '@oxlint/plugins';

const SERVER_FILE_PATH_PATTERN =
  /(?:^|\/)(?:(?:src\/)?(?:proxy|middleware)\.[cm]?[jt]sx?|(?:src\/)?app\/.+\.[cm]?[jt]sx?|actions?(?:\.[cm]?[jt]sx?|\/.+))$/i;
const TEST_FILE_PATTERN =
  /(?:^|\/)(?:__tests__|test|tests)\/|\.(?:test|spec|integration)\.[cm]?[jt]sx?$/i;
const SERVER_IMPORT_PATTERN =
  /^(?:server-only|next\/headers|@supabase\/ssr|.*(?:^|\/)supabase\/(?:server|admin)(?:\.[cm]?[jt]sx?)?)$/i;

function hasDirective(program: ESTree.Program, directive: string): boolean {
  for (const statement of program.body) {
    if (statement.type !== 'ExpressionStatement') break;
    if (statement.expression.type !== 'Literal' || typeof statement.expression.value !== 'string') {
      break;
    }
    if (statement.expression.value === directive) return true;
  }
  return false;
}

function isPropertyNamed(node: ESTree.MemberExpression, name: string): boolean {
  if (!node.computed && node.property.type === 'Identifier') {
    return node.property.name === name;
  }
  return node.computed && node.property.type === 'Literal' && node.property.value === name;
}

function isAuthGetSessionCall(node: ESTree.CallExpression): boolean {
  if (node.callee.type !== 'MemberExpression' || !isPropertyNamed(node.callee, 'getSession')) {
    return false;
  }
  const owner = node.callee.object;
  return owner.type === 'MemberExpression' && isPropertyNamed(owner, 'auth');
}

/** Disallow trusting unverified supabase.auth.getSession() in server code. */
export const noSupabaseServerGetSessionRule = defineRule({
  meta: {
    type: 'problem',
    docs: {
      description:
        'Disallow calling auth.getSession() in server code where cookie data is not cryptographically verified.',
    },
    messages: {
      unsafeServerGetSession:
        'Do not use auth.getSession() in server code. Call auth.getClaims() or auth.getUser() to verify the JWT.',
    },
    schema: [],
  },
  createOnce(context) {
    let isClientFile = false;
    let isServerFile = false;

    return {
      Program(program) {
        isClientFile = hasDirective(program, 'use client');
        const filename = context.filename.replace(/\\/g, '/');
        isServerFile =
          !isClientFile &&
          (hasDirective(program, 'use server') ||
            (!TEST_FILE_PATTERN.test(filename) && SERVER_FILE_PATH_PATTERN.test(filename)));
      },
      ImportDeclaration(node) {
        if (isClientFile || node.importKind === 'type') return;
        if (SERVER_IMPORT_PATTERN.test(node.source.value)) {
          isServerFile = true;
        }
      },
      CallExpression(node) {
        if (!isServerFile || isClientFile) return;
        if (isAuthGetSessionCall(node)) {
          context.report({ node, messageId: 'unsafeServerGetSession' });
        }
      },
    };
  },
});
