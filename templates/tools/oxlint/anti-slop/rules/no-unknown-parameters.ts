import { defineRule } from '@oxlint/plugins';
import type { ESTree } from '@oxlint/plugins';

type Parameter = ESTree.ParamPattern;
type ParameterOwner =
  | ESTree.ArrowFunctionExpression
  | ESTree.Function
  | ESTree.TSCallSignatureDeclaration
  | ESTree.TSConstructSignatureDeclaration
  | ESTree.TSConstructorType
  | ESTree.TSFunctionType
  | ESTree.TSMethodSignature;

function parameterAnnotation(parameter: Parameter): ESTree.TSTypeAnnotation | null | undefined {
  if (parameter.type === 'TSParameterProperty') {
    return parameterAnnotation(parameter.parameter);
  }
  if (parameter.type === 'RestElement') {
    return parameter.typeAnnotation ?? parameterAnnotation(parameter.argument);
  }
  if (parameter.type === 'AssignmentPattern') {
    return parameter.typeAnnotation ?? parameter.left.typeAnnotation;
  }
  return parameter.typeAnnotation;
}

function parameterName(parameter: Parameter, sourceText: string): string {
  if (parameter.type === 'TSParameterProperty') {
    return parameterName(parameter.parameter, sourceText);
  }
  if (parameter.type === 'AssignmentPattern') {
    return parameterName(parameter.left, sourceText);
  }
  if (parameter.type === 'RestElement') {
    return parameterName(parameter.argument, sourceText);
  }
  return parameter.type === 'Identifier'
    ? parameter.name
    : sourceText.replace(/\s*:\s*unknown\s*$/u, '');
}

function isPromiseRejectionHandler(node: ParameterOwner): boolean {
  if (node.type !== 'ArrowFunctionExpression' && node.type !== 'FunctionExpression') {
    return false;
  }
  const { parent } = node;
  if (parent.type !== 'CallExpression') return false;
  const { callee } = parent;
  if (
    callee.type !== 'MemberExpression' ||
    callee.computed ||
    callee.property.type !== 'Identifier'
  ) {
    return false;
  }
  if (callee.property.name === 'catch') {
    return parent.arguments[0] === node;
  }
  if (callee.property.name === 'then') {
    return parent.arguments[0]?.type !== 'SpreadElement' && parent.arguments[1] === node;
  }
  return false;
}

/** Disallow unknown inputs except `cause` and inline promise rejection handlers. */
export const noUnknownParametersRule = defineRule({
  meta: {
    type: 'problem',
    docs: {
      description:
        'Disallow explicitly unknown function parameters except `cause` and inline promise rejection handlers; decode unknown input at its I/O boundary instead.',
    },
    messages: {
      unknownParameter:
        'Parameter `{{parameter}}` leaves input unparsed. Accept a named domain type; run the expected schema or parser at the I/O boundary before calling this function.',
    },
  },
  createOnce(context) {
    const checkParameters = (node: ParameterOwner) => {
      const allowFirstUnknown = isPromiseRejectionHandler(node);
      for (const [index, parameter] of node.params.entries()) {
        if (allowFirstUnknown && index === 0 && parameter.type !== 'RestElement') continue;
        const annotation = parameterAnnotation(parameter);
        if (annotation?.typeAnnotation.type !== 'TSUnknownKeyword') continue;
        const name = parameterName(parameter, context.sourceCode.getText(parameter));
        if (name === 'cause') continue;
        context.report({
          node: annotation.typeAnnotation,
          messageId: 'unknownParameter',
          data: { parameter: name },
        });
      }
    };

    return {
      ArrowFunctionExpression: checkParameters,
      FunctionDeclaration: checkParameters,
      FunctionExpression: checkParameters,
      TSCallSignatureDeclaration: checkParameters,
      TSConstructSignatureDeclaration: checkParameters,
      TSConstructorType: checkParameters,
      TSDeclareFunction: checkParameters,
      TSEmptyBodyFunctionExpression: checkParameters,
      TSFunctionType: checkParameters,
      TSMethodSignature: checkParameters,
    };
  },
});
