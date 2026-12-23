// Marks <html> with data-input-modality: "keyboard" while the user drives the page
// with the keyboard; "pointer" after a click or touch (and at start). The rule in
// _base.scss silences :focus-visible rings in "pointer" mode, so rings do not show
// after mouse or touch use, nor when a script returns focus to a button.
const ATTRIBUTE = 'data-input-modality';
const IGNORED = new Set([
  'Escape',
  'Shift',
  'Control',
  'Alt',
  'Meta',
  'CapsLock',
  'Dead',
  'Unidentified',
]);
const TEXT_FIELD =
  'textarea,[contenteditable=""],[contenteditable="true"],input:not([type=button],[type=submit],[type=reset],[type=checkbox],[type=radio],[type=range],[type=file],[type=color])';

// Opening something with the keyboard (Enter, Space, a shortcut) counts as keyboard
// use, so its ring shows; typing inside a text field does not, and Escape never does.
export const isKeyboardNavigation = event => {
  if (IGNORED.has(event.key) || event.isComposing) return false;
  if (event.key === 'Tab')
    return !(event.ctrlKey || event.altKey || event.metaKey);
  return !event.target?.closest?.(TEXT_FIELD);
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
