import {
  EditorState,
  messageSchema,
  MessageMarkdownTransformer,
  MessageMarkdownSerializer,
} from '@chatwoot/prosemirror-schema';
import {
  withVariableSchema,
  tokenizeVariables,
  restoreVariableText,
  plainVariableDocument,
  variableText,
} from '../variableDocument';

const schema = withVariableSchema(messageSchema);
const texts = [
  '  Sra. {{ contact.name }}: {{contact.name}} 👩🏽‍💻  ',
  'Hola {{contact.name}}\n\nTu cita: {{ appointment.date }}\r\nGracias.\n',
  '{{contact.custom_attributes["nombre anterior"]}} y {{  dato_borrado  }}',
  '{{1}}{{10}}'.repeat(500),
];

describe('variable document persistence (F16 A4)', () => {
  it.each(texts)(
    'preserves every raw character through save/reload: %s',
    raw => {
      const doc = plainVariableDocument(schema, raw);
      const saved = JSON.stringify({ body: variableText(doc) });
      const reloaded = plainVariableDocument(schema, JSON.parse(saved).body);
      expect(variableText(reloaded)).toBe(raw);
      expect(reloaded.toJSON()).toEqual(doc.toJSON());
    }
  );

  it.each([
    '**Hola {{contact.name}}**, tu cita es el {{ appointment.date }}.',
    'Antes\n\n{{ contact.name }}\n\ndespués',
    '[{{ contact.name }}](https://example.test) y _{{dato_borrado}}_',
  ])('keeps the current Chatwoot Markdown output: %s', raw => {
    const original = new MessageMarkdownTransformer(schema).parse(raw);
    const baseline = MessageMarkdownSerializer.serialize(original);
    const state = EditorState.create({ doc: original });
    const doc = tokenizeVariables(state.tr).doc;
    expect(doc.toJSON()).not.toEqual(original.toJSON());
    expect(MessageMarkdownSerializer.serialize(restoreVariableText(doc))).toBe(
      baseline
    );
  });

  it('preserves the exact expression when text is inserted around a chip', () => {
    let state = EditorState.create({
      doc: plainVariableDocument(schema, '{{  contact.name }}'),
    });
    state = state.apply(tokenizeVariables(state.tr.insertText('Sra. ', 1)));
    state = state.apply(
      tokenizeVariables(state.tr.insertText(' 👋', state.doc.content.size - 1))
    );
    expect(variableText(state.doc)).toBe('Sra. {{  contact.name }} 👋');
  });
});
