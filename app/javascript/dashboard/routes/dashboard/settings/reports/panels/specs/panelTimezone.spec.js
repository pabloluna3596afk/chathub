import { resultDateRange } from '../panelBlocks';

const context = {
  since: 1797051600,
  until: 1797656399,
  timezone: 'America/Guayaquil',
};

it('does not repeat the account zone beside report dates', () => {
  expect(resultDateRange(context, 'en', 'America/Guayaquil')).not.toContain(
    'America/Guayaquil'
  );
});

it('identifies the preserved timezone of a saved panel when the account uses another', () => {
  const previous = { ...context };
  expect(resultDateRange(context, 'en', 'Europe/Madrid')).toContain(
    'America/Guayaquil'
  );
  expect(context).toEqual(previous);
});
