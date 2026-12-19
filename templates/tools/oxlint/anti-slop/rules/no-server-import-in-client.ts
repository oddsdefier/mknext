import { defineRule } from '@oxlint/plugins';

import type { ESTree } from '@oxlint/plugins';

const SERVER_SPECIFIER_EXACT = new Set([
  'server-only',
  'next/headers',
  'firebase-admin',
  '@neondatabase/serverless',
  'drizzle-orm',
  'convex/nextjs',
]);
const SERVER_SPECIFIER_PATTERN =
  /^(?:node:|firebase-admin\/|drizzle-orm\/|.*(?:^|\/)(?:(?:supabase|firebase)\/(?:server|admin)|db\/(?:index|client|server)|env\.server|[^/]*service-role)(?:\.[cm]?[jt]sx?)?$)/i;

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

function isServerOnlySpecifier(source: string): boolean {
  return SERVER_SPECIFIER_EXACT.has(source) || SERVER_SPECIFIER_PATTERN.test(source);
}

/** Reject server-only module imports inside 'use client' files. */
export const noServerImportInClientRule = defineRule({
  meta: {
    type: 'problem',
    docs: {
      description:
        'Disallow importing server-only modules, Node built-ins, next/headers, or server/admin Supabase clients inside "use client" components.',
    },
    messages: {
      serverImportInClient:
        'Do not import server module "{{source}}" inside a "use client" file. Move server logic to a Server Component, Server Action, or Route Handler.',
    },
    schema: [],
  },
  createOnce(context) {
    let isClientFile = false;

    const checkSource = (node: ESTree.Node, source: string | null | undefined) => {
      if (!isClientFile || typeof source !== 'string') return;
      if (isServerOnlySpecifier(source)) {
        context.report({ node, messageId: 'serverImportInClient', data: { source } });
      }
    };

    return {
      Program(program) {
        isClientFile = hasDirective(program, 'use client');
      },
      ImportDeclaration(node) {
        if (node.importKind === 'type') return;
        const hasValueSpecifier =
          node.specifiers.length === 0 ||
          node.specifiers.some(
            (specifier) => specifier.type !== 'ImportSpecifier' || specifier.importKind !== 'type',
          );
        if (!hasValueSpecifier) return;
        checkSource(node.source, node.source.value);
      },
      ExportNamedDeclaration(node) {
        if (node.exportKind === 'type' || !node.source) return;
        checkSource(node.source, node.source.value);
      },
      ExportAllDeclaration(node) {
        if (node.exportKind === 'type') return;
        checkSource(node.source, node.source.value);
      },
      ImportExpression(node) {
        if (node.source.type === 'Literal' && typeof node.source.value === 'string') {
          checkSource(node.source, node.source.value);
        }
      },
    };
  },
});
