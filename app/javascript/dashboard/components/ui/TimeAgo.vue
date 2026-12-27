<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useExactTimestamp } from 'shared/composables/useExactTimestamp';
import { useLocale } from 'shared/composables/useLocale';
import { useActivityClock } from 'dashboard/composables/useActivityTime';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  isAutoRefreshEnabled: { type: Boolean, default: true },
  lastActivityTimestamp: { type: [String, Date, Number], default: '' },
  createdAtTimestamp: { type: [String, Date, Number], default: '' },
  waitingSince: { type: Number, default: null },
});

const { t } = useI18n();
const { resolvedLocale } = useLocale();
const exactTimestamp = useExactTimestamp();
const clock = useActivityClock();
const mountedAt = Date.now();
const MINUTE_IN_SECONDS = 60;
const WAIT_UNITS = [
  ['day', 86400],
  ['hour', 3600],
  ['minute', MINUTE_IN_SECONDS],
];

const display = computed(() => {
  const now = props.isAutoRefreshEnabled ? clock.value : mountedAt;
  const locale = resolvedLocale.value;
  if (props.waitingSince) {
    const seconds = Math.max(0, now / 1000 - props.waitingSince);
    const [unit, divisor] =
      WAIT_UNITS.find(([, duration]) => seconds >= duration) ||
      WAIT_UNITS.at(-1);
    const value = Math.floor(seconds / divisor);
    const duration = unitDisplay =>
      new Intl.NumberFormat(locale, {
        style: 'unit',
        unit,
        unitDisplay,
      }).format(value);
    return {
      text: t('CHAT_LIST.CHAT_TIME_STAMP.WAITING', {
        duration: duration('short'),
      }),
      label: t('CHAT_LIST.CHAT_TIME_STAMP.WAITING_LABEL', {
        duration: duration('long'),
      }),
    };
  }
  return {
    text: `${dynamicTime(props.createdAtTimestamp, locale, 'narrow')} • ${dynamicTime(props.lastActivityTimestamp, locale, 'narrow')}`,
  };
});

const tooltipText = computed(() => {
  if (props.waitingSince) {
    return `${display.value.label}\n${t(
      'CHAT_LIST.CHAT_TIME_STAMP.HANDED_OFF_AT',
      {
        date: exactTimestamp(props.waitingSince),
      }
    )}`;
  }
  return `${t('CHAT_LIST.CHAT_TIME_STAMP.CREATED.OLDEST')} ${exactTimestamp(props.createdAtTimestamp)}\n${t('CHAT_LIST.CHAT_TIME_STAMP.LAST_ACTIVITY.NOT_ACTIVE')} ${exactTimestamp(props.lastActivityTimestamp)}`;
});
</script>

<template>
  <div
    v-tooltip.bottom="{
      content: tooltipText,
      popperClass: `${CHAT_ACTION_TOOLTIP_CLASS} whitespace-pre-line`,
      delay: { show: 1000, hide: 0 },
    }"
    class="ms-auto leading-4 text-xxs whitespace-nowrap"
    :class="
      waitingSince
        ? 'font-medium text-n-ruby-11'
        : 'text-n-slate-10 hover:text-n-slate-11'
    "
    :role="waitingSince ? 'timer' : undefined"
    :aria-label="display.label"
  >
    <span :aria-hidden="waitingSince ? true : undefined">{{
      display.text
    }}</span>
  </div>
</template>
