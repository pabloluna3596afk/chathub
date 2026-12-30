<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import DateField from 'next/date-field/DateField.vue';
import TimeField from 'next/time-field/TimeField.vue';
import { taskDateParts, taskDateValue } from 'dashboard/helper/taskDates';
import { todayKey } from 'dashboard/helper/calendarTime';

const props = defineProps({
  modelValue: { type: [String, Number], default: null },
  timezone: { type: String, required: true },
  preserveDraft: { type: Boolean, default: false },
});
const emit = defineEmits(['update:modelValue', 'validity']);
const { t, locale } = useI18n();
const timezoneLabel = computed(() => {
  const formatter = new Intl.DateTimeFormat(locale.value, {
    timeZone: props.timezone,
    timeZoneName: 'longGeneric',
  });
  const name = formatter
    .formatToParts(new Date())
    .find(part => part.type === 'timeZoneName').value;
  return formatter.resolvedOptions().timeZone === 'UTC'
    ? 'UTC'
    : name.charAt(0).toLocaleUpperCase(locale.value) + name.slice(1);
});
const date = ref('');
const time = ref('09:00');
const invalid = ref(false);
let draftTimezone;
watch(
  () => [props.modelValue, props.timezone],
  () => {
    if (props.preserveDraft && draftTimezone === props.timezone) return;
    draftTimezone = props.timezone;
    const parts = taskDateParts(props.modelValue, props.timezone);
    date.value = parts.date;
    time.value = parts.time;
  },
  { immediate: true }
);
const update = () => {
  const value = taskDateValue(date.value, time.value, props.timezone);
  invalid.value = Boolean(
    date.value && (!value || new Date(value).getTime() <= Date.now())
  );
  emit('validity', !invalid.value);
  if (!invalid.value) emit('update:modelValue', value);
};
</script>

<template>
  <div>
    <div class="grid grid-cols-2 gap-3">
      <DateField
        v-model="date"
        compact
        editable
        :min="todayKey(new Date(), timezone)"
        :timezone="timezone"
        :label="t('INTERNAL_TASKS.FORM.DATE')"
        @update:model-value="update"
      />
      <TimeField
        v-model="time"
        trailing-icon
        :label="t('INTERNAL_TASKS.FORM.TIME')"
        @update:model-value="update"
      />
    </div>
    <p class="mb-0 mt-1.5 text-xs text-n-slate-11">{{ timezoneLabel }}</p>
    <p v-if="invalid" role="alert" class="mt-1 text-xs text-n-ruby-11">
      {{ t('INTERNAL_TASKS.ERRORS.DATE') }}
    </p>
  </div>
</template>
