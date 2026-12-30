import { triggerCharacters } from '@chatwoot/prosemirror-schema/src/mentions/plugin';

// The package matcher includes text after the caret; searches end at the caret.
export const triggerBeforeCaret = (trigger, minChars = 0) => {
  const matchWord = triggerCharacters(trigger, minChars);
  return position => {
    const match = matchWord(position);
    if (!match) return null;
    const { from } = match.range;
    const queryStart = from + trigger.length;
    if (position.pos - queryStart < minChars) return null;
    return {
      range: { from, to: position.pos },
      text: position.doc.textBetween(queryStart, position.pos),
    };
  };
};
