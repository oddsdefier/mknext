import { defineRule } from '@oxlint/plugins';

import type { ESTree } from '@oxlint/plugins';

const PUBLIC_SECRET_PATTERN =
  /\bNEXT_PUBLIC_[A-Z0-9_]*(?:SERVICE_ROLE|SUPABASE_SECRET|SECRET_KEY|DATABASE_URL|POSTGRES_[A-Z0-9_]*|PRIVATE_KEY|ACCESS_TOKEN|DEPLOY_KEY|NEON_API_KEY|FIREBASE_CLIENT_EMAIL)\b/;
const PRIVILEGED_SECRET_ENV_PATTERN =
  /\b(?:SUPABASE_SERVICE_ROLE_KEY|SUPABASE_SECRET_KEY|SUPABASE_SERVICE_KEY|SUPABASE_ADMIN_KEY|SUPABASE_ACCESS_TOKEN|FIREBASE_PRIVATE_KEY|FIREBASE_CLIENT_EMAIL|CONVEX_DEPLOY_KEY|NEON_API_KEY|DATABASE_URL|DIRECT_URL|POSTGRES_URL|POSTGRES_PRISMA_URL)\b/;
const HARDCODED_SUPABASE_SECRET_PREFIX = /\b(?:sb_secret_[A-Za-z0-9_-]{8,}|sbp_[a-f0-9]{20,})\b/;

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

function getMemberName(node: ESTree.MemberExpression): string | null {
  if (!node.computed && node.property.type === 'Identifier') return node.property.name;
  if (node.computed && node.property.type === 'Literal' && typeof node.property.value === 'string') {
    return node.property.value;
  }
  return null;
}

/** Prevent exposing Supabase service/secret keys or auth.admin APIs to client bundles. */
export const noServiceRoleInClientRule = defineRule({
  meta: {
    type: 'problem',
    docs: {
      description:
        'Disallow referencing privileged Supabase/database secret keys or auth.admin APIs in "use client" files or NEXT_PUBLIC_* variables.',
    },
    messages: {
      publicSecretEnv:
        'Never expose "{{name}}" via NEXT_PUBLIC_*. Keep privileged keys strictly server-side.',
      clientSecretEnv:
        'Do not reference privileged server key "{{name}}" inside a "use client" file.',
      hardcodedSupabaseSecret:
        'Hardcoded Supabase secret token detected. Store secrets in server-only environment variables.',
      clientAuthAdmin:
        'Do not call auth.admin inside a "use client" file. Admin auth calls belong in privileged server code only.',
    },
    schema: [],
  },
  createOnce(context) {
    let isClientFile = false;

    const checkText = (node: ESTree.Node, text: string) => {
      if (HARDCODED_SUPABASE_SECRET_PREFIX.test(text)) {
        context.report({ node, messageId: 'hardcodedSupabaseSecret' });
        return;
      }
      const publicMatch = PUBLIC_SECRET_PATTERN.exec(text);
      if (publicMatch) {
        context.report({ node, messageId: 'publicSecretEnv', data: { name: publicMatch[0] } });
        return;
      }
      if (isClientFile) {
        const secretMatch = PRIVILEGED_SECRET_ENV_PATTERN.exec(text);
        if (secretMatch) {
          context.report({ node, messageId: 'clientSecretEnv', data: { name: secretMatch[0] } });
        }
      }
    };

    return {
      Program(program) {
        isClientFile = hasDirective(program, 'use client');
      },
      Identifier(node) {
        if (
          node.parent?.type === 'Property' &&
          node.parent.shorthand &&
          node.parent.value === node
        ) {
          return;
        }
        checkText(node, node.name);
      },
      Literal(node) {
        if (typeof node.value === 'string') {
          checkText(node, node.value);
        }
      },
      TemplateElement(node: ESTree.TemplateElement) {
        const text = node.value.cooked ?? node.value.raw;
        checkText(node, text);
      },
      MemberExpression(node) {
        if (!isClientFile) return;
        if (
          getMemberName(node) === 'admin' &&
          node.object.type === 'MemberExpression' &&
          getMemberName(node.object) === 'auth'
        ) {
          context.report({ node, messageId: 'clientAuthAdmin' });
        }
      },
    };
  },
});
