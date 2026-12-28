<script setup>
import DateField from 'dashboard/components-next/date-field/DateField.vue';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import TimeField from 'dashboard/components-next/time-field/TimeField.vue';
defineProps({
  readOnly: Boolean,
  invalidRange: Boolean,
  hideTimezone: Boolean,
  fixedDuration: Boolean,
});
const emit = defineEmits(['startChanged']);
const { timezoneLabel } = useCalendarTime();
const date = defineModel('date', { type: String, required: true });
const time = defineModel('time', { type: String, required: true });
const endTime = defineModel('endTime', { type: String, required: true });
</script>

<template>
  <div
    class="grid grid-cols-2 gap-3 sm:grid-cols-[minmax(0,1fr)_minmax(0,0.6fr)_minmax(0,0.6fr)]"
    data-testid="appointment-time-row"
  >
    <label
      class="col-span-2 flex min-w-0 flex-col gap-1.5 text-body-main text-n-slate-11 sm:col-span-1"
    >
      <span>{{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.DATE') }}</span>
      <DateField
        v-model="date"
        compact
        class="min-w-0 flex-1"
        :disabled="readOnly"
      />
    </label>
    <label class="flex min-w-0 flex-col gap-1.5 text-body-main text-n-slate-11">
      <span>{{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.START_TIME') }}</span>
      <TimeField
        v-model="time"
        class="min-w-0 flex-1"
        :aria-label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.START_TIME')"
        :disabled="readOnly"
        @update:model-value="emit('startChanged', $event)"
      />
    </label>
    <label class="flex min-w-0 flex-col gap-1.5 text-body-main text-n-slate-11">
      <span>{{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.END_TIME') }}</span>
      <TimeField
        v-model="endTime"
        class="min-w-0 flex-1"
        :aria-label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.END_TIME')"
        :disabled="readOnly || fixedDuration"
        :message="
          invalidRange ? $t('SIDEBAR.CALENDAR_PAGE.MODAL.INVALID_RANGE') : ''
        "
        :message-type="invalidRange ? 'error' : 'info'"
      />
    </label>
  </div>
  <p v-if="!hideTimezone" class="m-0 text-xs text-n-slate-11">
    {{ timezoneLabel }}
  </p>
</template>
