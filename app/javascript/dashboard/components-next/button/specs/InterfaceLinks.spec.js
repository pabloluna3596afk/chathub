import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { uiTokens } from '../../../../../../theme/uiTokens';

// These links belong to authored content, rather than dashboard controls.
const CONTENT_UNDERLINES = {
  'dashboard/components-next/calendar/InvitationEditor.vue': '[&_a]:underline',
  'dashboard/routes/dashboard/calendars/EventModal.vue': '[&_a]:underline',
  'dashboard/modules/widget-preview/components/WidgetHead.vue':
    '[&_a]:underline',
  'dashboard/components-next/copilot/CopilotAssistantMessage.vue':
    'prose-a:underline',
  'dashboard/components-next/message/bubbles/Fallback.vue':
    'text-n-brand underline',
  'dashboard/components-next/ToolList/ToolCards.vue': '[&_a]:underline',
  'dashboard/components-next/whatsapp/send-center/WhatsAppText.js':
    'text-n-blue-11 underline',
};

const productionFiles = directory =>
  readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
    const path = join(directory, entry.name).replaceAll('\\', '/');
    if (entry.isDirectory()) {
      return /^(fixtures|specs|__tests__|i18n)$/.test(entry.name)
        ? []
        : productionFiles(path);
    }
    return /\.(vue|js|scss|erb)$/.test(path) &&
      !/\.(spec|test|story)\./.test(path)
      ? [path]
      : [];
  });

it('keeps interface underlines out of dashboard, authentication and Super Admin', () => {
  const unexpected = [
    ...productionFiles('app/javascript/dashboard'),
    ...productionFiles('app/javascript/v3'),
    ...productionFiles('app/javascript/superadmin_pages'),
    ...productionFiles('app/views/super_admin'),
    ...productionFiles('app/views/fields'),
    ...productionFiles('enterprise/app/views'),
  ].flatMap(path => {
    let source = readFileSync(path, 'utf8').replace(
      /<!--[\s\S]*?-->|<%#[\s\S]*?%>/g,
      ''
    );
    const allowed = CONTENT_UNDERLINES[path.replace('app/javascript/', '')];
    if (allowed) source = source.replace(allowed, '');
    return /(?<![\w-])underline\b/.test(source) ? [path] : [];
  });

  expect(unexpected).toEqual([]);
});

it('loads the shared link styles in the login bundle', () => {
  expect(readFileSync('app/javascript/v3/App.vue', 'utf8')).toContain(
    "@import '../dashboard/assets/scss/links';"
  );
});

const paletteSource = readFileSync(
  'app/javascript/dashboard/assets/scss/_next-colors.scss',
  'utf8'
);
const palettes = paletteSource
  .split('  .dark {')
  .map(section =>
    Object.fromEntries(
      [...section.matchAll(/--([\w-]+): ([\d ]+);/g)].map(([, name, value]) => [
        name,
        value.split(' ').map(Number),
      ])
    )
  );
const luminance = rgb =>
  rgb.reduce((sum, value, index) => {
    const channel = value / 255;
    return (
      sum +
      (channel <= 0.04045
        ? channel / 12.92
        : ((channel + 0.055) / 1.055) ** 2.4) *
        [0.2126, 0.7152, 0.0722][index]
    );
  }, 0);
const contrast = (a, b) =>
  (Math.max(luminance(a), luminance(b)) + 0.05) /
  (Math.min(luminance(a), luminance(b)) + 0.05);

it.each(['light', 'dark'])(
  'distinguishes inline links from copy and surfaces in %s mode',
  theme => {
    const palette = palettes[theme === 'dark' ? 1 : 0];
    ['--link', '--link-hover'].forEach(token => {
      const link = uiTokens[theme][token].split(' ').map(Number);
      expect(contrast(link, palette['slate-12'])).toBeGreaterThanOrEqual(3);
      ['surface-1', 'solid-1', 'solid-2', 'background-color'].forEach(
        surface => {
          expect(contrast(link, palette[surface])).toBeGreaterThanOrEqual(4.5);
        }
      );
    });
    const styles = readFileSync(
      'app/javascript/dashboard/assets/scss/_links.scss',
      'utf8'
    );
    expect(styles).toContain('text-n-link hover:text-n-link-hover');
    expect(styles).toContain('p .ui-link');
    expect(styles).toContain('p .ui-link-button-blue');
    expect(styles).toContain('@apply text-n-slate-12');
    expect(styles).toContain('focus-visible:outline-n-brand');
    expect(styles).toContain('no-underline');
  }
);

it.each(['light', 'dark'])(
  'keeps standalone links readable on raised surfaces in %s mode',
  theme => {
    const palette = palettes[theme === 'dark' ? 1 : 0];
    const raised = uiTokens[theme]['--raised-color'].split(' ').map(Number);
    ['blue-11', 'blue-12'].forEach(token => {
      [palette['solid-3'], raised].forEach(surface => {
        expect(contrast(palette[token], surface)).toBeGreaterThanOrEqual(4.5);
      });
    });
    expect(
      readFileSync('app/javascript/dashboard/assets/scss/_links.scss', 'utf8')
    ).toContain('text-n-blue-11 hover:text-n-blue-12');
  }
);
