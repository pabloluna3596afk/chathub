import { mount } from '@vue/test-utils';
import { reactive, ref } from 'vue';
import { useCampaignTime } from '../useCampaignTime';

const account = vi.hoisted(() => ({ value: {} }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: account }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ locale: ref('en') }) }));

let wrapper;
let clock;
beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(new Date('2026-12-27T15:00:00Z'));
  account.value = reactive({
    calendar_timezone: 'America/Guayaquil',
    locale: 'es',
  });
  wrapper = mount({
    setup() {
      clock = useCampaignTime();
      return () => null;
    },
  });
});
afterEach(() => {
  wrapper.unmount();
  vi.useRealTimers();
});

it('uses the account zone for hydration and submission across year boundaries', () => {
  expect(clock.toInput('2027-01-01T01:00:00Z')).toBe('2026-12-31T20:00');
  expect(clock.toInstant('2026-12-31T20:00')).toBe('2027-01-01T01:00:00.000Z');
  account.value.calendar_timezone = 'Europe/Madrid';
  expect(clock.toInput('2027-01-01T01:00:00Z')).toBe('2027-01-01T02:00');
  expect(clock.toInstant('2027-01-01T02:00')).toBe('2027-01-01T01:00:00.000Z');
});
it('formats account language, 24-hour time and a year only when needed', () => {
  expect(clock.formatCampaignTime('2026-12-30T15:00:00Z')).toBe(
    '30 dic, 10:00'
  );
  expect(clock.formatCampaignTime('2027-01-07T15:00:00Z')).toBe(
    '7 ene 2027, 10:00'
  );
  expect(clock.formatCampaignTime('2025-01-07T15:00:00Z')).toBe(
    '7 ene 2025, 10:00'
  );
  expect(clock.timezoneLabel.value.toLowerCase()).toContain('ecuador');
});
it('retains leap day and rejects a nonexistent daylight-saving hour', () => {
  expect(clock.toInput(clock.toInstant('2028-02-29T10:00'))).toBe(
    '2028-02-29T10:00'
  );
  account.value.calendar_timezone = 'Europe/Madrid';
  expect(clock.toInstant('2027-03-28T02:30')).toBeNull();
  expect(clock.isInvalid('2027-03-28T02:30')).toBe(true);
});
it('uses the earlier repeated hour for a new time and preserves either saved occurrence', () => {
  account.value.calendar_timezone = 'Europe/Madrid';
  expect(clock.toInstant('2027-10-31T02:30')).toBe('2027-10-31T00:30:00.000Z');
  ['2027-10-31T00:30:00Z', '2027-10-31T01:30:00Z'].forEach(original => {
    expect(clock.toInstant(clock.toInput(original), original)).toBe(
      new Date(original).toISOString()
    );
  });
});
it('expires a time while the page stays open and advances the minimum at account midnight', async () => {
  expect(clock.isInvalid('2026-12-27T10:01')).toBe(false);
  await vi.advanceTimersByTimeAsync(61000);
  expect(clock.isInvalid('2026-12-27T10:01')).toBe(true);
  vi.setSystemTime(new Date('2026-12-28T05:00:00Z'));
  await vi.advanceTimersByTimeAsync(1000);
  expect(clock.minimumDate.value).toBe('2026-12-28');
});

it('uses the IANA zone when the locale only provides an offset name', () => {
  account.value.calendar_timezone = 'Etc/GMT+5';
  expect(clock.timezoneLabel.value).toBe('Etc/GMT+5');
});
