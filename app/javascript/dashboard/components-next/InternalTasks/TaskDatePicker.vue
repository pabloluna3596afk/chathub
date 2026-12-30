<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import Button from 'next/button/Button.vue';
import { addDaysKey, todayKey } from 'dashboard/helper/calendarTime';
import { taskDateParts, taskDateValue } from 'dashboard/helper/taskDates';
import {
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
} from 'dashboard/helper/chatActionMenu';
import TaskDueFields from './TaskDueFields.vue';

const props = defineProps({
  modelValue: { type: [String, Number], default: null },
  timezone: { type: String, required: true },
  label: { type: String, required: true },
  disabled: { type: Boolean, default: false },
});
const emit = defineEmits(['update:modelValue', 'openChange']);
const { t } = useI18n();
const open = ref(false);
const custom = ref(false);
const customFields = ref(null);
const DEFAULT_DUE_DELAY_MS = 60 * 60 * 1000;
watch(open, value => emit('openChange', value));
const items = computed(() => [
  { action: 'today', label: t('INTERNAL_TASKS.EDITOR.TODAY'), offset: 0 },
  { action: 'tomorrow', label: t('INTERNAL_TASKS.EDITOR.TOMORROW'), offset: 1 },
  { action: 'week', label: t('INTERNAL_TASKS.EDITOR.NEXT_WEEK'), offset: 7 },
  { action: 'custom', label: t('INTERNAL_TASKS.EDITOR.CHOOSE_DATE') },
  ...(props.modelValue
    ? [{ action: 'clear', label: t('INTERNAL_TASKS.EDITOR.REMOVE_DATE') }]
    : []),
]);
const select = async (item, close) => {
  if (item.action === 'custom') {
    custom.value = true;
    await nextTick();
    customFields.value?.querySelector('button, input')?.focus();
    return;
  }
  let value = null;
  if (item.action !== 'clear') {
    const date = addDaysKey(todayKey(new Date(), props.timezone), item.offset);
    const parts = taskDateParts(props.modelValue, props.timezone);
    const now = taskDateParts(
      new Date(Date.now() + DEFAULT_DUE_DELAY_MS).toISOString(),
      props.timezone
    );
    const time = item.offset === 0 ? now.time : parts.time;
    value = taskDateValue(date, time, props.timezone);
  }
  emit('update:modelValue', value);
  close(true);
};
</script>

<template>
  <MenuPopover
    v-model:open="open"
    chat-menu
    :close-on-tab="!custom"
    :close-on-select="false"
    :label="label"
    :panel-class="
      custom ? 'w-80 max-w-[calc(100vw-2rem)]' : 'w-56 max-w-[calc(100vw-2rem)]'
    "
    align="start"
    @update:open="custom = false"
  >
    <template #trigger="{ toggle }">
      <slot name="trigger" :toggle="toggle" :open="open">
        <Button
          type="button"
          intent="tertiary"
          :disabled="disabled"
          :label="label"
          @click="toggle"
        />
      </slot>
    </template>
    <template #content="{ close }">
      <div v-if="custom" ref="customFields" class="p-2">
        <TaskDueFields
          preserve-draft
          :model-value="modelValue"
          :timezone="timezone"
          @update:model-value="emit('update:modelValue', $event)"
        />
      </div>
      <button
        v-for="item in custom ? [] : items"
        :key="item.action"
        type="button"
        :class="[CHAT_ACTION_MENU_ROW_CLASS, CHAT_ACTION_MENU_NEUTRAL_CLASS]"
        @click="select(item, close)"
      >
        {{ item.label }}
      </button>
    </template>
  </MenuPopover>
</template>
