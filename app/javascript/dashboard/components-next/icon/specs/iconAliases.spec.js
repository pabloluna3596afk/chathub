import { globSync, readFileSync } from 'node:fs';
import { getIconCollections } from '@egoist/tailwindcss-icons';
import {
  ICON_ALIASES,
  withIconAliases,
} from '../../../../../../theme/iconAliases';
import { icons as woot } from '../../../../../../theme/icons';

// Filter operators and media glyphs that Lucide does not draw.
const ALLOWED =
  /^i-ph-(not-|equals|greater|less|member|superset)|^i-ph-(file-pdf|stop-fill|video-camera-fill|navigation-arrow-fill|whatsapp-logo|caret-line-right-bold)$|^i-teenyicons-(play|pause)-small-solid$|^i-material-symbols-speech-to-text$/;

const collections = {
  woot: { icons: woot },
  ...getIconCollections(['lucide', 'ph', 'teenyicons']),
};

describe('icon aliases', () => {
  it('replaces only drawings that exist, with the Lucide one', () => {
    const result = withIconAliases(collections);

    Object.entries(ICON_ALIASES).forEach(([source, target]) => {
      const [set, name] = source.split(':');
      expect(collections[set].icons, source).toHaveProperty([name]);
      expect(result[set].icons[name].body, source).toBe(
        collections.lucide.icons[target].body
      );
    });
  });

  it('keeps every other drawing as it was', () => {
    const { ph } = withIconAliases(collections);
    expect(ph.icons['equals-bold']).toBe(collections.ph.icons['equals-bold']);
  });

  it('finds no icon from another set without an alias', () => {
    const files = globSync(
      'app/javascript/{dashboard,v3}/**/*.{vue,js}'
    ).filter(file => !/spec|story|i18n|emoji-icon-picker/.test(file));
    const unlisted = files.flatMap(file =>
      [
        ...readFileSync(file, 'utf8').matchAll(
          /\bi-(ph|teenyicons|material-symbols)-([a-z0-9-]+)/g
        ),
      ]
        .filter(
          ([icon, set, name]) =>
            !ICON_ALIASES[`${set}:${name}`] && !ALLOWED.test(icon)
        )
        .map(([icon]) => `${icon} (${file})`)
    );

    expect(files.length).toBeGreaterThan(500);
    expect(unlisted).toEqual([]);
    // Reads every view from disk, which is slow on a busy machine.
  }, 60000);
});
