import { bindingForExpression } from './variablePresentation';

const VARIABLE = /\{\{[^{}]+\}\}/g;
const DATA_REFERENCE = /^[a-z_]\w*(?:\.\w+|\[['"][^'"]+['"]\])*$/i;
const LIQUID_LITERALS = new Set([
  'true',
  'false',
  'nil',
  'null',
  'empty',
  'blank',
]);
const expressionName = expression => expression.slice(2, -2).trim();

export const unknownVariablesIn = (texts, bindings, protectCode = false) => [
  ...new Set(
    texts.flatMap(text =>
      (
        (protectCode
          ? String(text ?? '').replace(/`(.*?)`/gs, '')
          : String(text ?? '')
        ).match(VARIABLE) || []
      ).filter(
        expression =>
          DATA_REFERENCE.test(expressionName(expression)) &&
          !LIQUID_LITERALS.has(expressionName(expression)) &&
          !bindingForExpression(expression, bindings) &&
          !bindings.some(binding => binding.key === expressionName(expression))
      )
    )
  ),
];

export const withoutUnknownVariables = (text, unknown, protectCode = false) => {
  const replace = part =>
    part.replace(VARIABLE, expression =>
      unknown.some(item => expressionName(item) === expressionName(expression))
        ? ''
        : expression
    );
  return protectCode
    ? String(text ?? '')
        .split(/(`.*?`)/gs)
        .map((part, index) => (index % 2 ? part : replace(part)))
        .join('')
    : replace(String(text ?? ''));
};
