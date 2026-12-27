<script setup>
import { computed, ref, watch } from 'vue';
import {
  addMonths,
  format,
  isValid,
  parseISO,
  setMonth,
  setYear,
} from 'date-fns';
import { useLocale } from 'shared/composables/useLocale';
import Popover from 'dashboard/components-next/popover/Popover.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import CalendarWeek from 'dashboard/components/ui/DatePicker/components/CalendarWeek.vue';
import CalendarMonth from 'dashboard/components/ui/DatePicker/components/CalendarMonth.vue';
import CalendarYear from 'dashboard/components/ui/DatePicker/components/CalendarYear.vue';
import { CHAT_ACTION_MENU_CLASS } from 'dashboard/helper/chatActionMenu';

const props = defineProps({
  modelValue: { type: String, default: '' },
  id: { type: String, required: true },
  label: { type: String, required: true },
  placeholder: { type: String, required: true },
  datetime: { type: Boolean, default: false },
  invalid: { type: Boolean, default: false },
  ariaDescribedby: { type: String, default: undefined },
});
const emit = defineEmits(['update:modelValue']);
const { resolvedLocale } = useLocale();
const picker = ref(null);
const trigger = ref(null);
const month = ref(
  props.modelValue && isValid(parseISO(props.modelValue))
    ? parseISO(props.modelValue)
    : new Date()
);
const view = ref('week');
const time = ref(props.modelValue.split('T')[1] || '00:00');
watch(
  () => props.modelValue,
  next => {
    if (next.includes('T')) time.value = next.split('T')[1];
  }
);
const value = computed(() =>
  props.modelValue ? parseISO(props.modelValue) : undefined
);
const text = computed(() =>
  value.value && isValid(value.value)
    ? new Intl.DateTimeFormat(resolvedLocale.value, {
        dateStyle: 'short',
        ...(props.datetime ? { timeStyle: 'short' } : {}),
      }).format(value.value)
    : props.modelValue || props.placeholder
);
const selectDate = date => {
  emit(
    'update:modelValue',
    `${format(date, 'yyyy-MM-dd')}${props.datetime ? `T${time.value}` : ''}`
  );
  if (!props.datetime) picker.value.hide();
};
const updateTime = next => {
  time.value = next;
  const date = props.modelValue.split('T')[0];
  if (date) emit('update:modelValue', `${date}T${next}`);
};
const selectMonth = index => {
  month.value = setMonth(month.value, index);
  view.value = 'week';
};
const selectYear = year => {
  month.value = setYear(month.value, year);
  view.value = 'month';
};
</script>

<template>
  <Popover
    ref="picker"
    disable-mobile-view
    focus-content
    content-role="dialog"
    :aria-label="label"
    :show-content-border="false"
    :surface-class="CHAT_ACTION_MENU_CLASS"
    @hide="restore => restore && trigger?.$el?.focus()"
  >
    <Button
      :id="id"
      ref="trigger"
      :label="text"
      :aria-label="label"
      :aria-invalid="invalid || undefined"
      :aria-describedby="ariaDescribedby"
      intent="secondary"
      size="sm"
      icon="i-lucide-calendar"
      trailing-icon
      class="w-full !justify-between !px-3 !font-normal"
      :class="{ '!text-n-slate-11': !modelValue }"
    />
    <template #content>
      <div class="w-[21.5rem] max-w-[calc(100vw-2rem)] p-3">
        <CalendarWeek
          v-if="view === 'week'"
          :current-date="new Date()"
          :start-current-date="month"
          :selected-start-date="value"
          @select-date="selectDate"
          @prev="month = addMonths(month, -1)"
          @next="month = addMonths(month, 1)"
          @set-view="(_, next) => (view = next)"
        />
        <CalendarMonth
          v-else-if="view === 'month'"
          :start-current-date="month"
          @select-month="selectMonth"
          @prev="month = setYear(month, month.getFullYear() - 1)"
          @next="month = setYear(month, month.getFullYear() + 1)"
          @set-view="(_, next) => (view = next)"
        />
        <CalendarYear
          v-else
          :start-current-date="month"
          @select-year="selectYear"
        />
        <Input
          v-if="datetime"
          :model-value="time"
          :aria-label="label"
          placeholder="HH:mm"
          class="mt-2"
          @update:model-value="updateTime"
        />
      </div>
    </template>
  </Popover>
</template>
