// ChatHub UI tokens (menu style): the single source for every control.
// Channels are "r g b" so Tailwind can apply alpha; the rest are CSS values.
// tailwind.config.js writes them as CSS variables and maps them to classes.
export const uiTokens = {
  light: {
    '--raised-from': '255 255 255',
    '--raised-to': '251 251 253',
    '--raised-hover-from': '247 247 249',
    '--raised-hover-to': '242 242 245',
    '--raised-shadow':
      'inset 0 1px 0 #fff, 0 0 0 0.05rem rgba(26, 26, 41, 0.12), 0 1px 2px rgba(25, 25, 38, 0.07)',
    '--ink': '33 33 35',
    '--ink-2': '93 93 97',
    '--ink-3': '111 111 116',
    '--hover': '0, 0, 0, 0.045',
    '--hover-strong': '0, 0, 0, 0.08',
    '--counter': '0, 0, 0, 0.055',
    '--counter-text': '72 72 76',
    '--counter-shadow': 'inset 0 0 0 0.03125rem rgba(0, 0, 0, 0.06)',
    '--primary-from': '10 110 241',
    '--primary-to': '9 101 221',
    '--primary-hover-from': '9 101 221',
    '--primary-hover-to': '8 92 201',
    '--primary-shadow':
      'inset 0 1px 0 rgba(255, 255, 255, 0.18), 0 1px 2px rgba(12, 36, 84, 0.28)',
  },
  dark: {
    '--raised-from': '48 48 49',
    '--raised-to': '42 42 43',
    '--raised-hover-from': '56 56 58',
    '--raised-hover-to': '49 49 51',
    '--raised-shadow':
      'inset 0 1px 0 #ffffff12, 0 0 0 1px #00000040, 0 1px 2px #0003',
    '--ink': '244 245 248',
    '--ink-2': '170 170 176',
    '--ink-3': '134 134 139',
    '--hover': '255, 255, 255, 0.05',
    '--hover-strong': '255, 255, 255, 0.09',
    '--counter': '255, 255, 255, 0.06',
    '--counter-text': '214 214 217',
    '--counter-shadow': 'inset 0 0 0 0.03125rem #ffffff0e',
    '--primary-from': '10 110 241',
    '--primary-to': '9 101 221',
    '--primary-hover-from': '9 101 221',
    '--primary-hover-to': '8 92 201',
    '--primary-shadow':
      'inset 0 1px 0 rgba(255, 255, 255, 0.14), 0 1px 2px rgba(0, 0, 0, 0.4)',
  },
};
