import { Fragment, Schema } from 'prosemirror-model';
import { EditorState } from '@chatwoot/prosemirror-schema';

const VARIABLE = /\{\{[^{}]+\}\}/g;

export const withVariableSchema = schema =>
  new Schema({
    nodes: schema.spec.nodes.addBefore('text', 'variable', {
      inline: true,
      group: 'inline',
      atom: true,
      selectable: true,
      attrs: { expression: {} },
      leafText: node => node.attrs.expression,
      parseDOM: [
        {
          tag: 'span[data-variable-expression]',
          getAttrs: element => ({
            expression: element.getAttribute('data-variable-expression'),
          }),
        },
      ],
      toDOM: node => [
        'span',
        { 'data-variable-expression': node.attrs.expression },
        node.attrs.expression,
      ],
    }),
    marks: schema.spec.marks,
  });

// Tokenize inside the user's transaction, so undo restores the entire edit.
export const tokenizeVariables = transaction => {
  const replacements = [];
  transaction.doc.descendants((node, position) => {
    if (!node.isText) return;
    [...node.text.matchAll(VARIABLE)].forEach(match => {
      replacements.push({
        from: position + match.index,
        to: position + match.index + match[0].length,
        node: transaction.doc.type.schema.nodes.variable.create(
          { expression: match[0] },
          null,
          node.marks
        ),
      });
    });
  });
  replacements.reverse().forEach(({ from, to, node }) => {
    transaction.replaceWith(from, to, node);
  });
  return transaction;
};

// The existing serializer only sees its original text/marks, never a UI label.
export const restoreVariableText = node => {
  if (node.type.name === 'variable')
    return node.type.schema.text(node.attrs.expression, node.marks);
  if (node.isLeaf) return node;
  const children = [];
  node.forEach(child => children.push(restoreVariableText(child)));
  if (children.every((child, index) => child === node.child(index)))
    return node;
  return node.copy(Fragment.fromArray(children));
};

export const plainVariableDocument = (schema, text) => {
  const doc = schema.node('doc', null, [
    schema.node('paragraph', null, text ? schema.text(text) : null),
  ]);
  return tokenizeVariables(EditorState.create({ doc }).tr).doc;
};

export const variableText = doc =>
  doc.textBetween(0, doc.content.size, '\n', node =>
    node.type.name === 'variable' ? node.attrs.expression : '\n'
  );
