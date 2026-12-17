import { defineRule } from '@oxlint/plugins';

import type { ESTree, Scope, SourceCode, Variable } from '@oxlint/plugins';

type CallArgument = ESTree.Argument | null | undefined;

const spyModuleMockMethods = new Set(['doMock', 'mock']);
const frameworkIdentifiers = new Set(['jest', 'vi', 'vitest']);
const globalObjectNames = new Set(['global', 'globalThis', 'self', 'window']);

function findDeclaredVariable(
  sourceCode: SourceCode,
  identifier: ESTree.IdentifierReference,
): Variable | null {
  for (
    let scope: Scope | null = sourceCode.getScope(identifier);
    scope !== null;
    scope = scope.upper
  ) {
    const variable = scope.set.get(identifier.name);
    if (variable !== undefined && variable.defs.length > 0) return variable;
  }
  return null;
}

function isInitializedOnce(variable: Variable): boolean {
  return (
    variable.defs.length === 1 &&
    variable.references.every((reference) => !reference.isWrite() || reference.init)
  );
}

function constantInitializer(
  sourceCode: SourceCode,
  node: ESTree.Expression,
): ESTree.Expression | null {
  if (node.type !== 'Identifier') return null;
  const variable = findDeclaredVariable(sourceCode, node);
  if (variable === null || !isInitializedOnce(variable)) return null;
  for (const { node: definition, parent } of variable.defs) {
    if (
      definition.type === 'VariableDeclarator' &&
      definition.id.type === 'Identifier' &&
      parent?.type === 'VariableDeclaration'
    ) {
      return definition.init;
    }
  }
  return null;
}

function resolveConstant(sourceCode: SourceCode, initial: ESTree.Expression): ESTree.Expression {
  const visited = new Set<ESTree.Expression>();
  let node = initial;
  while (!visited.has(node)) {
    visited.add(node);
    if (
      node.type === 'TSAsExpression' ||
      node.type === 'TSTypeAssertion' ||
      node.type === 'TSNonNullExpression' ||
      node.type === 'TSSatisfiesExpression'
    ) {
      node = node.expression;
      continue;
    }
    const next = constantInitializer(sourceCode, node);
    if (next === null) break;
    node = next;
  }
  return node;
}

function literalKey(
  sourceCode: SourceCode,
  initial: ESTree.Expression | null | undefined,
): string | null {
  if (initial === null || initial === undefined) return null;
  const node = resolveConstant(sourceCode, initial);
  if (node.type === 'TemplateLiteral' && node.expressions.length === 0) {
    return node.quasis[0]?.value.cooked ?? null;
  }
  return node.type === 'Literal' ? String(node.value) : null;
}

function memberPropertyName(sourceCode: SourceCode, node: ESTree.MemberExpression): string | null {
  if (!node.computed && node.property.type === 'Identifier') return node.property.name;
  return node.computed ? literalKey(sourceCode, node.property) : null;
}

function destructuredReference(
  sourceCode: SourceCode,
  node: ESTree.Expression,
): { object: ESTree.Expression; property: string } | null {
  if (node.type !== 'Identifier') return null;
  const variable = findDeclaredVariable(sourceCode, node);
  if (variable === null || !isInitializedOnce(variable)) return null;
  for (const { node: definition, parent } of variable.defs) {
    if (
      definition.type !== 'VariableDeclarator' ||
      definition.id.type !== 'ObjectPattern' ||
      parent?.type !== 'VariableDeclaration' ||
      definition.init === null
    ) {
      continue;
    }
    const match = definition.id.properties.find(
      (property): property is ESTree.BindingProperty =>
        property.type === 'Property' &&
        property.value.type === 'Identifier' &&
        property.value.name === node.name,
    );
    if (match === undefined) continue;
    const key =
      !match.computed && match.key.type === 'Identifier'
        ? match.key.name
        : match.key.type === 'PrivateIdentifier'
          ? null
          : literalKey(sourceCode, match.key);
    if (key !== null) return { object: definition.init, property: key };
  }
  return null;
}

function isNamespaceImport(sourceCode: SourceCode, initial: ESTree.Expression): boolean {
  const node = resolveConstant(sourceCode, initial);
  if (node.type !== 'Identifier') return false;
  const variable = findDeclaredVariable(sourceCode, node);
  if (variable === null) return false;
  return variable.defs.some(
    ({ node: definition, parent }) =>
      definition.type === 'ImportNamespaceSpecifier' &&
      parent?.type === 'ImportDeclaration' &&
      (parent.source.value === 'vitest' || parent.source.value === '@jest/globals'),
  );
}

function importedName(specifier: ESTree.ImportSpecifier): string {
  return specifier.imported.type === 'Identifier'
    ? specifier.imported.name
    : specifier.imported.value;
}

function isFrameworkObject(sourceCode: SourceCode, initial: ESTree.Expression): boolean {
  const node = resolveConstant(sourceCode, initial);
  if (node.type === 'MemberExpression') {
    const property = memberPropertyName(sourceCode, node);
    return (
      property !== null &&
      frameworkIdentifiers.has(property) &&
      isNamespaceImport(sourceCode, node.object)
    );
  }
  const reference = destructuredReference(sourceCode, node);
  if (reference !== null && frameworkIdentifiers.has(reference.property)) {
    return isNamespaceImport(sourceCode, reference.object);
  }
  if (node.type !== 'Identifier') return false;
  const variable = findDeclaredVariable(sourceCode, node);
  if (variable === null) return frameworkIdentifiers.has(node.name);
  return variable.defs.some(({ node: definition, parent }) => {
    if (parent?.type !== 'ImportDeclaration' || definition.type !== 'ImportSpecifier') return false;
    const name = importedName(definition);
    return (
      (parent.source.value === 'vitest' && (name === 'vi' || name === 'vitest')) ||
      (parent.source.value === '@jest/globals' && name === 'jest')
    );
  });
}

// Mirror `landmines-testing/no-test-doubles` `jestFramework` so the two rules partition cleanly.
function isJestFrameworkCallee(sourceCode: SourceCode, callee: ESTree.Expression): boolean {
  const target = resolveConstant(sourceCode, callee);
  if (target.type !== 'MemberExpression') return false;
  const node = resolveConstant(sourceCode, target.object);
  if (node.type !== 'Identifier') return false;
  const variable = findDeclaredVariable(sourceCode, node);
  if (variable === null) return node.name === 'jest';
  return variable.defs.some(
    ({ parent }) => parent?.type === 'ImportDeclaration' && parent.source.value === '@jest/globals',
  );
}

function isGlobalObject(sourceCode: SourceCode, initial: ESTree.Expression): boolean {
  const node = resolveConstant(sourceCode, initial);
  return (
    node.type === 'Identifier' &&
    globalObjectNames.has(node.name) &&
    findDeclaredVariable(sourceCode, node) === null
  );
}

function nativePropertyPath(sourceCode: SourceCode, initial: ESTree.Expression): string | null {
  let node = resolveConstant(sourceCode, initial);
  const seen = new Set<ESTree.Expression>();
  const segments: Array<string> = [];
  while (!seen.has(node)) {
    seen.add(node);
    const reference = destructuredReference(sourceCode, node);
    if (reference !== null) {
      segments.unshift(reference.property);
      if (isGlobalObject(sourceCode, reference.object)) return segments.join('.');
      node = resolveConstant(sourceCode, reference.object);
      continue;
    }
    if (node.type === 'Identifier' && findDeclaredVariable(sourceCode, node) === null) {
      return [node.name, ...segments].join('.');
    }
    if (node.type !== 'MemberExpression') return null;
    const property = memberPropertyName(sourceCode, node);
    if (property === null) return null;
    segments.unshift(property);
    if (isGlobalObject(sourceCode, node.object)) return segments.join('.');
    node = resolveConstant(sourceCode, node.object);
  }
  return null;
}

function resolvedArrayElements(sourceCode: SourceCode, value: CallArgument): Array<CallArgument> {
  if (value === null || value === undefined || value.type === 'SpreadElement') return [];
  const resolved = resolveConstant(sourceCode, value);
  return resolved.type === 'ArrayExpression' ? [...resolved.elements] : [];
}

function unwrapInvocation(
  sourceCode: SourceCode,
  call: ESTree.CallExpression,
): { callee: ESTree.Expression; args: Array<CallArgument> } {
  let target = resolveConstant(sourceCode, call.callee);
  let args: Array<CallArgument> = [...call.arguments];
  const visited = new Set<ESTree.Expression>();
  while (!visited.has(target)) {
    visited.add(target);
    if (target.type === 'CallExpression') {
      const bound = resolveConstant(sourceCode, target.callee);
      if (bound.type !== 'MemberExpression' || memberPropertyName(sourceCode, bound) !== 'bind') {
        break;
      }
      args.unshift(...target.arguments.slice(1));
      target = resolveConstant(sourceCode, bound.object);
      continue;
    }
    if (nativePropertyPath(sourceCode, target) === 'Reflect.apply') {
      const [fn, , list] = args;
      if (fn === null || fn === undefined || fn.type === 'SpreadElement') break;
      args = resolvedArrayElements(sourceCode, list);
      target = resolveConstant(sourceCode, fn);
      continue;
    }
    if (target.type !== 'MemberExpression') break;
    const method = memberPropertyName(sourceCode, target);
    if (method === 'call') {
      args = args.slice(1);
    } else if (method === 'apply') {
      args = resolvedArrayElements(sourceCode, args[1]);
    } else {
      break;
    }
    target = resolveConstant(sourceCode, target.object);
  }
  return { callee: target, args };
}

function frameworkMethodName(sourceCode: SourceCode, callee: ESTree.Expression): string | null {
  if (callee.type === 'MemberExpression') {
    return isFrameworkObject(sourceCode, callee.object)
      ? memberPropertyName(sourceCode, callee)
      : null;
  }
  const reference = destructuredReference(sourceCode, callee);
  return reference !== null && isFrameworkObject(sourceCode, reference.object)
    ? reference.property
    : null;
}

function isObservationOptions(node: CallArgument): boolean {
  return (
    node?.type === 'ObjectExpression' &&
    node.properties.length === 1 &&
    node.properties.some(
      (property) =>
        property.type === 'Property' &&
        !property.computed &&
        ((property.key.type === 'Identifier' && property.key.name === 'spy') ||
          (property.key.type === 'Literal' && property.key.value === 'spy')) &&
        property.value.type === 'Literal' &&
        property.value.value === true,
    )
  );
}

function isExemptedSpyModuleMock(sourceCode: SourceCode, call: ESTree.CallExpression): boolean {
  const { callee, args } = unwrapInvocation(sourceCode, call);
  if (args.length !== 2 || !isObservationOptions(args[1])) return false;
  const method = frameworkMethodName(sourceCode, callee);
  return (
    method !== null &&
    spyModuleMockMethods.has(method) &&
    !isJestFrameworkCallee(sourceCode, callee)
  );
}

/** Ban Vitest observation-only module mocking exempted by `landmines-testing/no-test-doubles`. */
export const noModuleMockingRule = defineRule({
  meta: {
    type: 'problem',
    docs: {
      description:
        'Disallow Vitest `{ spy: true }` module mocking calls (`mock` and `doMock`) exempted by `landmines-testing/no-test-doubles`; inject real dependencies instead.',
    },
    messages: {
      moduleMock:
        'Replace `{ spy: true }` module mocking with dependency injection through a real interface, service layer, or faithful test implementation.',
    },
  },
  createOnce(context) {
    return {
      CallExpression(node) {
        if (isExemptedSpyModuleMock(context.sourceCode, node)) {
          context.report({ node, messageId: 'moduleMock' });
        }
      },
    };
  },
});
