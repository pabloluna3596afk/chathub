const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

async function main() {
  const source = path.resolve(
    __dirname,
    '../../app/javascript/dashboard/routes/dashboard/settings/ai/supportTasks.js'
  );
  const moduleUrl = `data:text/javascript;base64,${Buffer.from(
    fs.readFileSync(source, 'utf8')
  ).toString('base64')}`;
  const { bagState } = await import(moduleUrl);
  const limits = {
    totalCount: 1000,
    consumed: 1000,
    currentAvailable: 250,
    extraAvailable: 250,
  };
  const actual = bagState({ limits, mode: 'included' });
  console.log(JSON.stringify({ limits, actual, expectedKind: 'ok' }, null, 2));
  assert.equal(
    actual.kind,
    'ok',
    'Quedan 250 créditos extra: la pantalla no debe anunciar «Se acabó»'
  );
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
