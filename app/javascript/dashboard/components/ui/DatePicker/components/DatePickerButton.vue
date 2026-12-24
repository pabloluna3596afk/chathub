<script setup>
import { computed } from 'vue';
import { dateRanges } from '../helpers/DatePickerHelper';
import { isSameYear, isValid } from 'date-fns';
import { useLocale } from 'shared/composables/useLocale';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  selectedStartDate: Date,
  selectedEndDate: Date,
  selectedRange: {
    type: String,
    default: '',
  },
  showMonthNavigation: {
    type: Boolean,
    default: false,
  },
  canNavigateNext: {
    type: Boolean,
    default: false,
  },
  navigationLabel: {
    type: String,
    default: null,
  },
});

const emit = defineEmits(['open', 'navigateMonth']);
const { resolvedLocale } = useLocale();
const { t } = useI18n();

const formatDateRange = computed(() => {
  const startDate = props.selectedStartDate;
  const endDate = props.selectedEndDate;

  if (!isValid(startDate) || !isValid(endDate)) {
    return t('DATE_PICKER.DATE_RANGE_OPTIONS.CUSTOM_RANGE');
  }

  const crossesYears = !isSameYear(startDate, endDate);

  const formatDate = (date, showYear) =>
    new Intl.DateTimeFormat(resolvedLocale.value, {
      calendar: 'gregory',
      month: 'short',
      day: 'numeric',
      ...(showYear ? { year: 'numeric' } : {}),
    }).format(date);
  return `${formatDate(startDate, crossesYears)} - ${formatDate(endDate, true)}`;
});

const activeDateRange = computed(
  () => dateRanges.find(range => range.value === props.selectedRange).label
);

const openDatePicker = () => {
  emit('open');
};
</script>

<template>
  <div
    class="inline-flex max-w-full flex-wrap lg:flex-nowrap items-center gap-1"
  >
    <button
      type="button"
      class="inline-flex min-w-0 max-w-full min-h-8 lg:min-h-0 relative [@media(hover:none)]:before:absolute [@media(hover:none)]:before:inset-x-0 [@media(hover:none)]:before:-inset-y-1 [@media(hover:none)]:before:content-[''] items-center rounded-lg gap-2 py-1.5 px-3 lg:h-8 bg-n-alpha-2 hover:bg-n-alpha-1 active:bg-n-alpha-1"
      @click="openDatePicker"
    >
      <Icon
        icon="i-lucide-calendar-range"
        class="text-n-slate-11 size-3.5 flex-shrink-0"
      />
      <span
        class="min-w-0 break-words text-sm font-medium text-n-slate-12 lg:truncate"
      >
        {{ navigationLabel || $t(activeDateRange) }}
      </span>
      <span
        class="text-sm font-medium text-n-slate-11 min-w-0 break-words whitespace-normal lg:whitespace-nowrap lg:truncate"
      >
        {{ formatDateRange }}
      </span>
      <Icon
        icon="i-lucide-chevron-down"
        class="text-n-slate-12 size-4 flex-shrink-0"
      />
    </button>
    <NextButton
      v-if="showMonthNavigation"
      v-tooltip.top="$t('DATE_PICKER.PREVIOUS_PERIOD')"
      slate
      faded
      sm
      icon="i-lucide-chevron-left"
      class="rtl:rotate-180"
      @click="emit('navigateMonth', 'prev')"
    />
    <NextButton
      v-if="showMonthNavigation"
      v-tooltip.top="$t('DATE_PICKER.NEXT_PERIOD')"
      slate
      faded
      sm
      icon="i-lucide-chevron-right"
      class="rtl:rotate-180"
      :disabled="!canNavigateNext"
      @click="emit('navigateMonth', 'next')"
    />
  </div>
</template>
