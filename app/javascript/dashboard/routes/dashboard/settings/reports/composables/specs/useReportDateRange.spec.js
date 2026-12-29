import { computed } from 'vue';
import { formatReportDate } from 'dashboard/helper/reportFormatters';
import { useReportDateRange } from '../useReportDateRange';

const { currentAccount } = vi.hoisted(() => ({
  currentAccount: { value: {} },
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountTimezone: computed(() => currentAccount.value.reporting_timezone),
  }),
}));

describe('account report dates', () => {
  afterEach(() => vi.useRealTimers());

  it.each([
    ['America/Guayaquil', '2026-12-29T05:00:00.000Z', 24],
    ['America/Mexico_City', '2026-12-29T06:00:00.000Z', 24],
    ['Europe/Madrid', '2026-12-28T23:00:00.000Z', 24],
    ['UTC', '2026-12-29T00:00:00.000Z', 24],
  ])(
    'uses %s for a selected civil day and URL restoration',
    (zone, expected, hours) => {
      currentAccount.value = { reporting_timezone: zone };
      const dates = useReportDateRange();
      const start = dates.getUnixStartOfDay(new Date(2026, 11, 29));
      const end = dates.getUnixEndOfDay(new Date(2026, 11, 29));
      expect(new Date(start * 1000).toISOString()).toBe(expected);
      expect(end - start + 1).toBe(hours * 3600);
      expect(dates.fromUnixTime(start).getDate()).toBe(29);
      expect(dates.fromUnixTime(end).getDate()).toBe(29);
    }
  );

  it.each([
    ['America/Guayaquil', 'Dec 28'],
    ['America/Mexico_City', 'Dec 28'],
    ['Europe/Madrid', 'Dec 29'],
    ['UTC', 'Dec 29'],
  ])('keeps chart labels on the %s business day', (zone, label) => {
    currentAccount.value = { reporting_timezone: zone };
    const date = useReportDateRange().fromUnixTime(
      Date.parse('2026-12-29T00:30:00Z') / 1000
    );
    expect(formatReportDate(date, 'day', 'en')).toBe(label);
  });

  it.each([
    [2, 29, 23],
    [9, 25, 25],
  ])('uses the Madrid civil day across DST (%s/%s)', (month, day, hours) => {
    currentAccount.value = { reporting_timezone: 'Europe/Madrid' };
    const dates = useReportDateRange();
    const selected = new Date(2026, month, day);
    expect(
      dates.getUnixEndOfDay(selected) - dates.getUnixStartOfDay(selected) + 1
    ).toBe(hours * 3600);
  });

  it('uses the account day when the browser is already in the next day', () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date('2026-12-29T00:30:00Z'));
    currentAccount.value = { reporting_timezone: 'America/Guayaquil' };
    expect(useReportDateRange().referenceDate.value.getDate()).toBe(28);
  });
});
