<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import DateField from 'next/date-field/DateField.vue';
import TimeField from 'next/time-field/TimeField.vue';
import { useCampaignTime } from 'dashboard/composables/useCampaignTime';

const props = defineProps({ original: { type: String, default: '' } });
const value = defineModel({ type: String, default: '' });
const { t } = useI18n();
const DEFAULT_SCHEDULE_TIME = '09:00';
const { minimumDate, timezone, timezoneLabel, isInvalid } = useCampaignTime();
const date = computed({
  get: () => value.value?.split('T')[0] || '',
  set: next => {
    value.value = `${next}T${value.value?.split('T')[1] || DEFAULT_SCHEDULE_TIME}`;
  },
});
const time = computed({
  get: () => value.value?.split('T')[1] || DEFAULT_SCHEDULE_TIME,
  set: next => {
    value.value = `${date.value}T${next}`;
  },
});
</script>

<template>
  <div class="flex min-w-0 flex-col gap-2">
    <div class="grid grid-cols-[minmax(0,1fr)_7rem] gap-2">
      <DateField
        v-model="date"
        class="[&_button[aria-haspopup=dialog]]:h-8"
        :min="minimumDate"
        :timezone="timezone"
        :label="t('CAMPAIGN.SCHEDULE.DATE')"
      />
      <TimeField v-model="time" :label="t('CAMPAIGN.SCHEDULE.TIME')" />
    </div>
    <p class="mb-0 text-xs text-n-slate-11">{{ timezoneLabel }}</p>
    <p
      v-if="isInvalid(value, props.original)"
      role="alert"
      class="mb-0 text-sm text-n-ruby-11"
    >
      {{ t('CAMPAIGN.SCHEDULE.INVALID') }}
    </p>
  </div>
</template>
