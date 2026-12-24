// @vitest-environment node
import { readFileSync } from 'node:fs';
import postcss from 'postcss';
import tailwind from 'tailwindcss';
import config from '../../../../../tailwind.config';

const read = path => readFileSync(path, 'utf8');
const buttonSource = read(
  'app/javascript/dashboard/components-next/button/Button.vue'
);
const baseScss = read('app/javascript/dashboard/assets/scss/_base.scss');

const generate = async content => {
  const result = await postcss([
    tailwind({ ...config, content: [{ raw: content }] }),
  ]).process('@tailwind base; @tailwind utilities;', { from: undefined });
  return result.css;
};

describe('UI tokens as generated CSS', () => {
  it('builds each surface from a solid colour plus a sheen layer', async () => {
    const css = await generate(
      'bg-ctl-raised bg-ctl-raised-hover bg-ctl-primary bg-ctl-primary-hover'
    );
    ['raised', 'raised-hover', 'primary', 'primary-hover'].forEach(name => {
      const rule = css.match(
        new RegExp(`\\.bg-ctl-${name} \\{([^}]*)\\}`)
      )?.[1];
      expect(rule, name).toContain('background-color: rgb(var(--');
      expect(rule, name).toContain('background-image: var(--');
    });
  });

  it('lets a consumer colour or brand gradient win over the surface', async () => {
    const css = await generate(
      'bg-ctl-primary !bg-n-blue-11 !bg-gradient-to-r from-[#833AB4]'
    );
    expect(css).toMatch(/\.\\!bg-n-blue-11 \{[^}]*!important/);
    expect(css).toMatch(
      /\.\\!bg-gradient-to-r \{[^}]*background-image[^}]*!important/
    );
  });

  it('keeps dark tokens without a safelist and the native focus-visible variant', async () => {
    const css = await generate('dark:bg-red-500 focus-visible:ring-2');
    expect(css).toContain('[class~="dark"]');
    expect(css).toContain('.focus-visible\\:ring-2:focus-visible');
    expect(css).not.toContain('data-input-modality');
  });

  it('widens the touch area of every button to 40px without resizing it', async () => {
    const css = await generate(buttonSource);
    expect(css).toMatch(
      /@media\s*\(hover:\s*none\)[\s\S]*max\(100%,\s*2\.5rem\)/
    );
  });

  it('keeps the select arrow: both layers are declared after the field @apply', () => {
    const block = baseScss.match(/\nselect \{([\s\S]*?)\n\}\n/)[1];
    const apply = block.indexOf('@apply field-base');
    const image = block.indexOf('background-image:');
    expect(apply).toBeGreaterThan(-1);
    expect(image).toBeGreaterThan(apply);
    expect(block).toMatch(
      /background-image: url\(.*\), var\(--raised-image\);/
    );
    expect(block).toContain('background-size: 9px 6px, auto');
    expect(block).toContain('background-repeat: no-repeat, no-repeat');
  });

  it('silences rings only in pointer mode, outside text fields', () => {
    expect(baseScss).toMatch(
      /html\[data-input-modality='pointer'\] \{\s+:focus-visible:not\(input\)/
    );
    expect(baseScss).toContain('--tw-ring-shadow: 0 0 #0000 !important');
  });

  it('draws the field focus line in blue only for keyboard use', () => {
    expect(baseScss).toMatch(
      /html\[data-input-modality='keyboard'\] \{\s+&,\s+body \{\s+--focus-line: #2781f6;/
    );
    expect(baseScss).toMatch(
      /html,\s+body \{\s+--focus-line: rgb\(var\(--slate-7\)\);/
    );
    expect(baseScss).toContain('focus:[outline-color:var(--focus-line)]');
    expect(baseScss).not.toContain('focus:outline-n-brand dark');
  });
});
