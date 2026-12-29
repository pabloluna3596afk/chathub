import { accountTimeZoneOptions } from '../timeZoneOptions';

describe('accountTimeZoneOptions', () => {
  afterEach(() => vi.restoreAllMocks());

  it('keeps the server-resolved zone without choosing a default in the browser', () => {
    vi.spyOn(Intl, 'supportedValuesOf').mockReturnValue([]);
    expect(accountTimeZoneOptions()).toEqual([{ value: 'UTC', label: 'UTC' }]);
    expect(accountTimeZoneOptions('America/Guayaquil')).toContainEqual({
      value: 'America/Guayaquil',
      label: 'America/Guayaquil',
    });
  });

  it('keeps a saved zone the browser does not list', () => {
    const values = accountTimeZoneOptions('Etc/Custom').map(
      option => option.value
    );

    expect(values).toContain('Etc/Custom');
  });

  it('has no repeated zones and readable labels', () => {
    const options = accountTimeZoneOptions('America/Guayaquil');
    const values = options.map(option => option.value);

    expect(new Set(values).size).toBe(values.length);
    expect(options.find(o => o.value === 'America/Los_Angeles').label).toBe(
      'America/Los Angeles'
    );
  });
});
