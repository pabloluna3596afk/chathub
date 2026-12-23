// Marks <html> with data-input-modality: "keyboard" while the user navigates
// with Tab, arrows, Home or End; "pointer" after a click or touch (and at
// start). The Tailwind `focus-visible:` variant (see tailwind.config.js) is
// off in "pointer" mode, so rings do not show after mouse or touch use, nor
// when focus returns to a button by script (closing a dialog).
const ATTRIBUTE = 'data-input-modality';
const ALWAYS = new Set(['Tab']);
const CARET_KEYS = new Set([
  'ArrowUp',
  'ArrowDown',
  'ArrowLeft',
  'ArrowRight',
  'Home',
  'End',
]);
const TEXT_FIELD =
  'textarea,[contenteditable=""],[contenteditable="true"],input:not([type=button],[type=submit],[type=reset],[type=checkbox],[type=radio],[type=range],[type=file],[type=color])';

export const isKeyboardNavigation = event => {
  if (event.ctrlKey || event.altKey || event.metaKey) return false;
  if (ALWAYS.has(event.key)) return true;
  // Arrows, Home and End move the caret inside a text field, not the focus.
  return CARET_KEYS.has(event.key) && !event.target?.closest?.(TEXT_FIELD);
};

export function initKeyboardFocus(doc = document) {
  const root = doc.documentElement;
  const keyboard = () => root.setAttribute(ATTRIBUTE, 'keyboard');
  const pointer = () => root.setAttribute(ATTRIBUTE, 'pointer');
  const onKeyDown = event => {
    if (isKeyboardNavigation(event)) keyboard();
  };
  pointer();
  doc.addEventListener('keydown', onKeyDown, true);
  ['pointerdown', 'mousedown', 'touchstart'].forEach(name =>
    doc.addEventListener(name, pointer, true)
  );
  return () => {
    doc.removeEventListener('keydown', onKeyDown, true);
    ['pointerdown', 'mousedown', 'touchstart'].forEach(name =>
      doc.removeEventListener(name, pointer, true)
    );
    root.removeAttribute(ATTRIBUTE);
  };
}
