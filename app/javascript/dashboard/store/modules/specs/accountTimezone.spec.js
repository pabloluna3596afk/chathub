import { getters } from '../accounts';

it.each(['America/Guayaquil', 'America/Mexico_City', 'Europe/Madrid', 'UTC'])(
  'uses the server-resolved %s before the account request finishes',
  zone => {
    const rootGetters = {
      getCurrentUser: { accounts: [{ id: 3, reporting_timezone: zone }] },
    };
    const timezone = getters.getTimezone({ records: [] }, {}, {}, rootGetters);
    expect(timezone('3')).toBe(zone);
  }
);

it('prefers an updated account over an earlier profile and keeps account scopes apart', () => {
  const rootGetters = {
    getCurrentUser: {
      accounts: [
        { id: 3, reporting_timezone: 'America/Guayaquil' },
        { id: 4, reporting_timezone: 'Europe/Madrid' },
      ],
    },
  };
  const timezone = getters.getTimezone(
    { records: [{ id: 3, reporting_timezone: 'UTC' }] },
    {},
    {},
    rootGetters
  );
  expect(timezone(3)).toBe('UTC');
  expect(timezone(4)).toBe('Europe/Madrid');
});
