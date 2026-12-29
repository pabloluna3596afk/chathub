import { computed } from 'vue';
import { endOfDay, getUnixTime, startOfDay } from 'date-fns';
import { utcToZonedTime, zonedTimeToUtc } from 'date-fns-tz';
import { useAccount } from 'dashboard/composables/useAccount';

export function useReportDateRange() {
  const { accountTimezone: timezone } = useAccount();
  const accountDate = (date = new Date()) =>
    utcToZonedTime(date, timezone.value);
  const referenceDate = computed(() => accountDate());
  const fromUnixTime = value =>
    utcToZonedTime(new Date(value * 1000), timezone.value);
  const getUnixStartOfDay = date =>
    getUnixTime(zonedTimeToUtc(startOfDay(date), timezone.value));
  const getUnixEndOfDay = date =>
    getUnixTime(zonedTimeToUtc(endOfDay(date), timezone.value));

  return {
    timezone,
    accountDate,
    referenceDate,
    fromUnixTime,
    getUnixStartOfDay,
    getUnixEndOfDay,
  };
}
