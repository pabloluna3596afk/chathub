import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { findNativeScrollbars } from '../../../../../../scripts/scrollbar-policy.mjs';
import exceptions from '../scrollbar-exceptions.json';

it('rejects a new system scrollbar on the same surface as a shared scrollbar', () => {
  const source =
    '<template><div v-overlay-scrollbar class="overflow-y-auto" /><div class="overflow-y-auto" /></template>';
  expect(findNativeScrollbars(source)).toHaveLength(1);
});

it('also checks script-generated classes and Tailwind applied inside style blocks', () => {
  expect(
    findNativeScrollbars(
      '<script setup>const classes = "overflow-y-auto";</script><template><div /></template><style>.body { @apply overflow-y-auto; }</style>'
    )
  ).toHaveLength(2);
});

it('preserves intentionally hidden, responsive and horizontal surfaces', () => {
  expect(
    findNativeScrollbars(
      '<template><div class="overflow-x-auto" /><div class="md:overflow-y-auto no-scrollbar" /></template>'
    )
  ).toEqual([]);
  expect(
    findNativeScrollbars(
      '<template><div class="md:overflow-y-auto" /></template>'
    )
  ).toHaveLength(1);
});

it('requires the shared scrollbar or an exact, justified exception across app and enterprise', () => {
  const files = execFileSync(
    'git',
    [
      'ls-files',
      '--cached',
      '--others',
      '--exclude-standard',
      'app',
      'enterprise',
    ],
    {
      encoding: 'utf8',
    }
  )
    .trim()
    .split('\n')
    .filter(
      file =>
        file.endsWith('.vue') &&
        !/(?:^|\/)(?:specs|__tests__|fixtures)\/|\.(?:spec|test|stories)\./.test(
          file
        )
    );
  const unexpected = files.flatMap(file =>
    findNativeScrollbars(readFileSync(file, 'utf8'))
      .filter(
        finding =>
          !exceptions.some(
            exception =>
              exception.file === file &&
              exception.tag === finding.tag &&
              exception.classes === finding.classes &&
              exception.reason
          )
      )
      .map(finding => `${file}:${finding.line} (${finding.tag})`)
  );
  expect(unexpected).toEqual([]);
}, 30000);
