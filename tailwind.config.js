const { slateDark } = require('@radix-ui/colors');
import { colors } from './theme/colors';
import { icons } from './theme/icons';
import { withIconAliases } from './theme/iconAliases';
import { uiTokens } from './theme/uiTokens';
const defaultTheme = require('tailwindcss/defaultTheme');
const jumpbar = require('@chatwoot/jumpbar/tailwind');
const {
  iconsPlugin,
  getIconCollections,
} = require('@egoist/tailwindcss-icons');

const defaultSansFonts = [
  '-apple-system',
  'system-ui',
  'BlinkMacSystemFont',
  '"Segoe UI"',
  'Roboto',
  '"Helvetica Neue"',
  'Tahoma',
  'Arial',
  'sans-serif !important',
];

const tailwindConfig = {
  darkMode: 'class',
  presets: [jumpbar],
  content: [
    './enterprise/app/views/**/*.erb',
    './app/javascript/superadmin_pages/**/*.vue',
    './app/javascript/widget/**/*.vue',
    './app/javascript/v3/**/*.vue',
    './app/javascript/v3/components/Auth/**/*.js',
    './app/javascript/dashboard/**/*.vue',
    './app/javascript/portal/**/*.vue',
    './app/javascript/shared/**/*.vue',
    './app/javascript/survey/**/*.vue',
    './app/javascript/dashboard/components-next/**/*.vue',
    './app/javascript/dashboard/helper/**/*.js',
    './app/javascript/dashboard/directives/**/*.js',
    './app/javascript/dashboard/composables/**/*.js',
    './app/javascript/dashboard/modules/**/*.js',
    './app/javascript/dashboard/components-next/**/*.js',
    './app/javascript/dashboard/routes/dashboard/**/**/*.js',
    './app/views/**/*.erb',
    './node_modules/@chatwoot/jumpbar/dist/*.js',
  ],
  theme: {
    extend: {
      colors: {
        'crm-menu': {
          light: '#f3f3f5',
          dark: '#181818',
          text: '#5d5d61',
          'text-dark': '#aaaab0',
          muted: '#6f6f74',
          'muted-dark': '#86868b',
          strong: '#212123',
          'strong-dark': '#f4f5f8',
          border: '#e2e2e6',
          'border-dark': '#2b2b2b',
          'group-line': 'rgba(26, 26, 41, 0.08)',
          'group-line-dark': 'rgba(255, 255, 255, 0.08)',
        },
        'crm-channel': {
          whatsapp: { DEFAULT: '#098a43', dark: '#25d366' },
          instagram: { DEFAULT: '#c92383', dark: '#f052a8' },
          messenger: { DEFAULT: '#0875e1', dark: '#4b9dff' },
          telegram: { DEFAULT: '#087ba5', dark: '#47b9ed' },
          line: { DEFAULT: '#07852f', dark: '#32c759' },
          gmail: { DEFAULT: '#c5291c', dark: '#ff6d61' },
          outlook: { DEFAULT: '#006bb8', dark: '#47b3ff' },
          // Generic mailbox: indigo-blue, apart from Outlook and Messenger blues.
          email: { DEFAULT: '#3d4fd1', dark: '#8d9bff' },
        },
        jumpbar: {
          background: colors.n.background,
          foreground: colors.n.slate[12],
          'muted-foreground': colors.n.slate[11],
          'subtle-foreground': colors.n.slate[10],
          muted: colors.n.alpha[2],
          subtle: colors.n.alpha[1],
          border: colors.n.weak,
          ring: colors.n.strong.replace('<alpha-value>', '0.5'),
          primary: colors.n.brand,
          'primary-soft': `${colors.n.brand}1a`,
          overlay: colors.n.alpha.black1,
          online: colors.n.teal[10],
          busy: colors.n.amber[10],
          offline: colors.n.slate[10],
        },
      },
      // Control scale shared by buttons, fields and dialog footers.
      spacing: {
        'ctl-xs': '1.5rem',
        ctl: '2rem',
        'ctl-lg': '2.5rem',
        'ctl-touch': '2.75rem',
      },
      borderRadius: { ctl: '0.4375rem' },
      boxShadow: {
        'ctl-raised': 'var(--raised-shadow)',
        'ctl-counter': 'var(--counter-shadow)',
        'ctl-primary': 'var(--primary-shadow)',
      },
      fontFamily: {
        sans: defaultSansFonts,
        inter: ['Inter', ...defaultSansFonts],
        interDisplay: ['InterDisplay', ...defaultSansFonts],
      },
      fontWeight: {
        420: '420',
        440: '440',
        460: '460',
        520: '520',
        620: '620',
      },
      typography: {
        bubble: {
          css: {
            color: 'rgb(var(--slate-12))',
            lineHeight: '1.6',
            fontSize: '14px',
            '*': {
              '&:first-child': {
                marginTop: '0',
              },
            },
            overflowWrap: 'anywhere',

            strong: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
            },

            b: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
            },

            h1: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
              fontSize: '1.25rem',
              '&:first-child': {
                marginTop: '0',
              },
            },
            h2: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
              fontSize: '1rem',
              '&:first-child': {
                marginTop: '0',
              },
            },
            h3: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
              fontSize: '1rem',
              '&:first-child': {
                marginTop: '0',
              },
            },
            hr: {
              marginTop: '1.5em',
              marginBottom: '1.5em',
            },
            a: {
              color: 'rgb(var(--slate-12))',
              textDecoration: 'underline',
            },
            ul: {
              paddingInlineStart: '0',
              listStylePosition: 'inside',
            },
            ol: {
              paddingInlineStart: '0',
              listStylePosition: 'inside',
            },
            'ul > li': {
              marginBlockEnd: '0.5em',
              listStyleType: 'disc',
              paddingInlineStart: '1.5em',
              textIndent: '-1.5em',
            },
            'ol > li': {
              marginBlockEnd: '0.5em',
              listStyleType: 'decimal',
              paddingInlineStart: '1.5em',
              textIndent: '-1.5em',
            },
            'li > p:first-child': {
              display: 'inline',
            },
            'li > *': {
              textIndent: '0',
            },
            blockquote: {
              color: 'rgb(var(--slate-11))',
              borderLeft: `4px solid rgb(var(--black-alpha-1))`,
              paddingLeft: '1em',
              '[dir="rtl"] &': {
                borderLeft: 'none',
                paddingLeft: '0',
                borderRight: `4px solid rgb(var(--black-alpha-1))`,
                paddingRight: '1em',
              },
              '[dir="ltr"] &': {
                borderRight: 'none',
                paddingRight: '0',
              },
            },
            code: {
              backgroundColor: 'rgb(var(--alpha-3))',
              color: 'rgb(var(--slate-11))',
              padding: '0.2em 0.4em',
              borderRadius: '4px',
              fontSize: '0.95em',
              '&::before': {
                content: `none`,
              },
              '&::after': {
                content: `none`,
              },
            },
            pre: {
              backgroundColor: 'rgb(var(--alpha-3))',
              padding: '1em',
              borderRadius: '6px',
              overflowX: 'auto',
            },
            table: {
              width: '100%',
              borderCollapse: 'collapse',
            },
            th: {
              padding: '0.75em',
              color: 'rgb(var(--slate-12))',
              border: `none`,
              textAlign: 'start',
              fontWeight: '600',
            },
            tr: {
              border: `none`,
            },
            td: {
              padding: '0.75em',
              border: `none`,
            },
            img: {
              maxWidth: '100%',
              height: 'auto',
              marginTop: 'unset',
              marginBottom: 'unset',
            },
          },
        },
      },
    },
    screens: {
      xs: '480px',
      sm: '640px',
      md: '768px',
      lg: '1024px',
      xl: '1280px',
      '2xl': '1536px',
      '3xl': '1900px',
    },
    fontSize: {
      ...defaultTheme.fontSize,
      xxxs: '0.5rem',
      xxs: '0.625rem',
      ctl: ['0.8125rem', '1rem'],
    },
    colors: {
      transparent: 'transparent',
      white: '#fff',
      'modal-backdrop-light': 'rgba(0, 0, 0, 0.4)',
      'modal-backdrop-dark': 'rgba(0, 0, 0, 0.6)',
      current: 'currentColor',
      ...colors,
      body: slateDark.slate7,
    },
    keyframes: {
      ...defaultTheme.keyframes,
      wiggle: {
        '0%': { transform: 'translateX(0)' },
        '15%': { transform: 'translateX(0.375rem)' },
        '30%': { transform: 'translateX(-0.375rem)' },
        '45%': { transform: 'translateX(0.375rem)' },
        '60%': { transform: 'translateX(-0.375rem)' },
        '75%': { transform: 'translateX(0.375rem)' },
        '90%': { transform: 'translateX(-0.375rem)' },
        '100%': { transform: 'translateX(0)' },
      },
      'step-done': {
        '0%': { opacity: 0, transform: 'scale(0.5)' },
        '100%': { opacity: 1, transform: 'scale(1)' },
      },
      'step-line': {
        '0%': { transform: 'scaleX(0)' },
        '100%': { transform: 'scaleX(1)' },
      },
      'fade-in-up': {
        '0%': { opacity: 0, transform: 'translateY(0.5rem)' },
        '100%': { opacity: 1, transform: 'translateY(0)' },
      },
      'loader-pulse': {
        '0%': { opacity: 0.4 },
        '50%': { opacity: 1 },
        '100%': { opacity: 0.4 },
      },
      'card-select': {
        '0%, 100%': {
          transform: 'translateX(0)',
        },
        '50%': {
          transform: 'translateX(1px)',
        },
      },
      shake: {
        '0%, 100%': { transform: 'translateX(0)' },
        '25%': { transform: 'translateX(0.234375rem)' },
        '50%': { transform: 'translateX(-0.234375rem)' },
        '75%': { transform: 'translateX(0.234375rem)' },
      },
    },
    animation: {
      ...defaultTheme.animation,
      wiggle: 'wiggle 0.5s ease-in-out',
      'fade-in-up': 'fade-in-up 0.3s ease-out',
      'loader-pulse': 'loader-pulse 1.5s cubic-bezier(0.4, 0, 0.6, 1) infinite',
      'card-select': 'card-select 0.25s ease-in-out',
      shake: 'shake 0.3s ease-in-out 0s 2',
    },
  },
  plugins: [
    // UI tokens as CSS variables, plus the surfaces that mix colour and sheen.
    ({ addBase, addUtilities }) => {
      // An attribute selector is never purged for lack of a matching class name.
      addBase({ ':root': uiTokens.light, '[class~="dark"]': uiTokens.dark });
      const surface = (name, image) => ({
        'background-color': `rgb(var(--${name}))`,
        'background-image': `var(--${image})`,
      });
      addUtilities({
        '.bg-ctl-raised': surface('raised-color', 'raised-image'),
        '.bg-ctl-raised-hover': surface('raised-hover-color', 'raised-image'),
        '.bg-ctl-primary': surface('primary-color', 'primary-image'),
        '.bg-ctl-primary-hover': surface(
          'primary-hover-color',
          'primary-image'
        ),
      });
    },
    // eslint-disable-next-line
    require('@tailwindcss/typography'),
    iconsPlugin({
      collections: withIconAliases({
        woot: { icons },
        ...getIconCollections([
          'lucide',
          'logos',
          'ri',
          'ph',
          'material-symbols',
          'teenyicons',
          'fluent',
        ]),
      }),
    }),
  ],
};

module.exports = tailwindConfig;
