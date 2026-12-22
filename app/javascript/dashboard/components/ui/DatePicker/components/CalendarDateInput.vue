<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useLocale } from 'shared/composables/useLocale';
import { parse, isValid, isAfter, isBefore } from 'date-fns';
import {
  formatDateInput,
  getIntlDateFormatForLocale,
  CALENDAR_TYPES,
} from '../helpers/DatePickerHelper';

const props = defineProps({
  calendarType: {
    type: String,
    default: '',
  },
  dateValue: Date,
  compareDate: Date,
  isDisabled: Boolean,
});

const emit = defineEmits(['update', 'validate']);

const { START_CALENDAR, END_CALENDAR } = CALENDAR_TYPES;
const { resolvedLocale } = useLocale();
const { t } = useI18n();
const inputValue = ref('');
const errorMessage = ref('');

const datePattern = computed(() =>
  getIntlDateFormatForLocale(resolvedLocale.value)
);

const dateFormat = computed(() => datePattern.value.toUpperCase());

watch(
  [() => props.dateValue, resolvedLocale],
  () => {
    inputValue.value = isValid(props.dateValue)
      ? formatDateInput(props.dateValue, resolvedLocale.value)
      : '';
    errorMessage.value = '';
  },
  { immediate: true }
);

const parsedDate = () => {
  if (
    isValid(props.dateValue) &&
    inputValue.value === formatDateInput(props.dateValue, resolvedLocale.value)
  ) {
    return props.dateValue;
  }
  return parse(inputValue.value, datePattern.value, new Date());
};

const validateDate = (compareDate = props.compareDate) => {
  const dateValue = parsedDate();
  if (!isValid(dateValue)) {
    errorMessage.value = t('DATE_PICKER.INVALID_FORMAT', {
      format: dateFormat.value,
    });
    return false;
  }

  const { calendarType } = props;
  const isStartCalendar = calendarType === START_CALENDAR;
  const isEndCalendar = calendarType === END_CALENDAR;

  if (compareDate && isStartCalendar && isAfter(dateValue, compareDate)) {
    errorMessage.value = t('DATE_PICKER.INVALID_START');
  } else if (compareDate && isEndCalendar && isBefore(dateValue, compareDate)) {
    errorMessage.value = t('DATE_PICKER.INVALID_END');
  } else {
    errorMessage.value = '';
    emit('update', dateValue);
    emit('validate', dateValue);
    return true;
  }
  return false;
};

defineExpose({ parsedDate, validateDate });
</script>

<template>
  <label
    class="min-h-[5.125rem] flex flex-col items-start lg:px-5 gap-1.5 pt-4 w-full"
  >
    <span class="text-sm font-medium text-n-slate-12">
      {{
        calendarType === START_CALENDAR
          ? $t('DATE_PICKER.DATE_RANGE_INPUT.START')
          : $t('DATE_PICKER.DATE_RANGE_INPUT.END')
      }}
    </span>
    <input
      v-model="inputValue"
      type="text"
      class="!text-sm !mb-0 disabled:!outline-n-strong min-h-11 lg:min-h-0"
      :placeholder="dateFormat"
      :disabled="isDisabled"
      :aria-invalid="!!errorMessage"
      :aria-describedby="
        errorMessage ? `date-${calendarType}-error` : undefined
      "
      @blur="() => validateDate()"
      @keydown.enter.prevent="() => validateDate()"
    />
    <span
      v-if="errorMessage"
      :id="`date-${calendarType}-error`"
      class="text-xs text-n-ruby-9"
      role="alert"
      >{{ errorMessage }}</span
    >
  </label>
</template>
