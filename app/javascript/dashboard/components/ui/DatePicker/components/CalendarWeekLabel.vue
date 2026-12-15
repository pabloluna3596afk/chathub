<script setup>
import { computed } from 'vue';
import { useLocale } from 'shared/composables/useLocale';
import { calendarWeeks } from '../helpers/DatePickerHelper';

const { resolvedLocale } = useLocale();
const weekdays = computed(() =>
  calendarWeeks.map(day => ({
    id: day.id,
    // January 1, 2024 was a Monday, matching the calendar's week start.
    label: new Intl.DateTimeFormat(resolvedLocale.value, {
      weekday: 'short',
    }).format(new Date(2024, 0, day.id)),
  }))
);
</script>

<template>
  <div class="max-w-md mx-auto grid grid-cols-7 gap-0 lg:gap-2">
    <div
      v-for="day in weekdays"
      :key="day.id"
      class="flex items-center justify-center font-medium text-sm w-11 lg:w-9 h-7 py-1.5 px-2"
    >
      {{ day.label }}
    </div>
  </div>
</template>
