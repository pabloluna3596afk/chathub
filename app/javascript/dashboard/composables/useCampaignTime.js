import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useNow } from '@vueuse/core';
import { useAccount } from 'dashboard/composables/useAccount';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';

export function useCampaignTime() {
  const { locale } = useI18n();
  const { currentAccount } = useAccount();
  const { timezone, dateAndTimeParts, rangeFromStartEnd, todayKey } =
    useCalendarTime();
  const language = computed(() => currentAccount.value?.locale || locale.value);
  const now = useNow({ interval: 1000 });
  const minimumDate = computed(() => todayKey(now.value));
  const timezoneLabel = computed(() => {
    const label = new Intl.DateTimeFormat(language.value, {
      timeZone: timezone.value,
      timeZoneName: 'longGeneric',
    })
      .formatToParts(now.value)
      .find(part => part.type === 'timeZoneName')?.value;
    return label && !/^(GMT|UTC)(?:[+-]|$)/.test(label)
      ? label.charAt(0).toLocaleUpperCase(language.value) + label.slice(1)
      : timezone.value;
  });
  const toInput = value => {
    if (!value) return '';
    const iso =
      typeof value === 'number' ? new Date(value * 1000).toISOString() : value;
    const { date, time } = dateAndTimeParts(iso);
    return `${date}T${time}`;
  };
  const toInstant = (value, original) => {
    if (!value) return null;
    const [date, time] = value.split('T');
    const instant = rangeFromStartEnd(date, time, time, {
      start: original,
    }).start;
    return instant ? new Date(instant).toISOString() : null;
  };
  const isInvalid = (value, original) => {
    const instant = toInstant(value, original);
    return !instant || new Date(instant).getTime() <= now.value.getTime();
  };
  const formatCampaignTime = value => {
    if (!value) return '';
    const date = new Date(typeof value === 'number' ? value * 1000 : value);
    const year = dateAndTimeParts(date.toISOString()).date.slice(0, 4);
    return new Intl.DateTimeFormat(language.value, {
      timeZone: timezone.value,
      day: 'numeric',
      month: 'short',
      ...(year !== minimumDate.value.slice(0, 4) ? { year: 'numeric' } : {}),
      hour: '2-digit',
      minute: '2-digit',
      hourCycle: 'h23',
    }).format(date);
  };
  return {
    now,
    minimumDate,
    timezone,
    timezoneLabel,
    toInput,
    toInstant,
    isInvalid,
    formatCampaignTime,
  };
}
