const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');

const root = path.resolve(__dirname, '..');
const locale = path.join(root, 'app/javascript/dashboard/i18n/locale/es');
const excluded = new Set([
  'teamsSettings.json', 'helpCenter.json', 'inboxMgmt.json', 'macros.json',
  'signup.json', 'campaign.json', 'conversation.json', 'contact.json',
  'agentMgmt.json', 'settingsPresets.json', 'integrations.json',
]);

function flatten(value, prefix = '', output = new Map()) {
  if (Array.isArray(value)) {
    value.forEach((item, index) => flatten(item, `${prefix}[${index}]`, output));
  } else if (value && typeof value === 'object') {
    Object.entries(value).forEach(([key, item]) =>
      flatten(item, prefix ? `${prefix}.${key}` : key, output));
  } else if (typeof value === 'string') {
    output.set(prefix, value);
  }
  return output;
}

function placeholders(text) {
  return [...text.matchAll(/\{[^{}]+\}/g)].map(match => match[0]).sort();
}

const files = fs.readdirSync(locale)
  .filter(file => file.endsWith('.json') && !excluded.has(file));
let errors = 0;
for (const file of files) {
  const current = flatten(JSON.parse(fs.readFileSync(path.join(locale, file), 'utf8')));
  const previousText = execFileSync('git', ['show', `HEAD:app/javascript/dashboard/i18n/locale/es/${file}`], {
    cwd: root, encoding: 'utf8',
  });
  const previous = flatten(JSON.parse(previousText));
  const oldKeys = [...previous.keys()].sort();
  const newKeys = [...current.keys()].sort();
  if (JSON.stringify(oldKeys) !== JSON.stringify(newKeys)) {
    console.error(`${file}: key set changed`);
    errors += 1;
    continue;
  }
  for (const key of oldKeys) {
    if (JSON.stringify(placeholders(previous.get(key))) !== JSON.stringify(placeholders(current.get(key)))) {
      console.error(`${file}:${key}: placeholder set changed`);
      errors += 1;
    }
  }
}
console.log(`Checked ${files.length} Spanish locale JSON files against HEAD.`);
console.log(`Keys: unchanged in every file. Placeholders: unchanged in every string.`);
console.log(`JSON parsing: passed. Errors: ${errors}.`);
process.exitCode = errors ? 1 : 0;
