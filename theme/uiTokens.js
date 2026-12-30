// ChatHub UI tokens (menu style): the single source for every control.
// Channels are "r g b" so Tailwind can apply alpha; the rest are CSS values.
// tailwind.config.js writes them as CSS variables and maps them to classes.
// A raised/primary surface is a solid colour plus a translucent sheen, so a
// consumer that sets its own background colour still keeps the relief.
export const uiTokens = {
  light: {
    '--raised-color': '251 251 253',
    '--raised-hover-color': '242 242 245',
    '--raised-image':
      'linear-gradient(to bottom, rgba(255, 255, 255, 0.6), rgba(255, 255, 255, 0))',
    '--raised-shadow':
      'inset 0 1px 0 #fff, 0 0 0 0.05rem rgba(26, 26, 41, 0.12), 0 1px 2px rgba(25, 25, 38, 0.07)',
    '--primary-color': '8 98 214',
    '--primary-hover-color': '8 90 195',
    '--primary-image':
      'linear-gradient(to bottom, rgba(255, 255, 255, 0.08), rgba(255, 255, 255, 0))',
    '--primary-shadow':
      'inset 0 1px 0 rgba(255, 255, 255, 0.18), 0 1px 2px rgba(12, 36, 84, 0.28)',
    '--ink': '33 33 35',
    '--ink-2': '93 93 97',
    '--ink-3': '104 104 109',
    '--link': '8 109 224',
    '--link-hover': '7 104 216',
    '--hover': '0, 0, 0, 0.045',
    '--hover-strong': '0, 0, 0, 0.08',
    '--counter': '226, 226, 230, 1',
    '--counter-danger': '190 18 60',
    '--snackbar-action': '191 219 254',
    '--counter-text': '72 72 76',
    '--counter-shadow': 'inset 0 0 0 0.03125rem rgba(0, 0, 0, 0.06)',
  },
  dark: {
    '--raised-color': '42 42 43',
    '--raised-hover-color': '49 49 51',
    '--raised-image':
      'linear-gradient(to bottom, rgba(255, 255, 255, 0.03), rgba(255, 255, 255, 0))',
    '--raised-shadow':
      'inset 0 1px 0 #ffffff12, 0 0 0 1px #00000040, 0 1px 2px #0003',
    '--primary-color': '8 98 214',
    '--primary-hover-color': '8 90 195',
    '--primary-image':
      'linear-gradient(to bottom, rgba(255, 255, 255, 0.08), rgba(255, 255, 255, 0))',
    '--primary-shadow':
      'inset 0 1px 0 rgba(255, 255, 255, 0.14), 0 1px 2px rgba(0, 0, 0, 0.4)',
    '--ink': '244 245 248',
    '--ink-2': '170 170 176',
    '--ink-3': '164 164 169',
    '--link': '40 133 253',
    '--link-hover': '41 135 255',
    '--hover': '255, 255, 255, 0.05',
    '--hover-strong': '255, 255, 255, 0.09',
    '--counter': '49, 49, 51, 1',
    '--counter-danger': '190 18 60',
    '--snackbar-action': '191 219 254',
    '--counter-text': '214 214 217',
    '--counter-shadow': 'inset 0 0 0 0.03125rem #ffffff0e',
  },
};
