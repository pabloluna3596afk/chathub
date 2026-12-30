<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import Button from 'next/button/Button.vue';
import Input from 'next/input/Input.vue';
import Dialog from 'next/dialog/Dialog.vue';

const props = defineProps({
  task: { type: Object, required: true },
  disabled: { type: Boolean, default: false },
});
const emit = defineEmits(['change']);
const { t } = useI18n();
const open = ref(false);
const menu = ref(null);
const asksReason = ref(false);
const reason = ref('');
const cancelDialog = ref(null);
const states = [
  'pending',
  'in_progress',
  'waiting_external',
  'blocked',
  'completed',
];
const sections = computed(() => [
  {
    items: states.map(value => ({
      action: 'status',
      value,
      label: t(`INTERNAL_TASKS.STATUS.${value.toUpperCase()}`),
      isSelected: props.task.status === value,
    })),
  },
  { items: [{ action: 'delete', label: t('INTERNAL_TASKS.EDITOR.CANCEL') }] },
]);
const cancel = () => {
  open.value = false;
  cancelDialog.value.open();
};
const select = item => {
  if (item.action === 'delete') {
    cancel();
    return;
  }
  if (item.value === 'blocked') {
    asksReason.value = true;
    reason.value = props.task.blockedReason || '';
    return;
  }
  menu.value.close(true);
  asksReason.value = false;
  emit('change', { status: item.value });
};
const block = () => {
  if (!reason.value.trim()) return;
  emit('change', { status: 'blocked', blocked_reason: reason.value.trim() });
  menu.value.close(true);
  asksReason.value = false;
};
const confirmCancel = () => {
  emit('change', { status: 'cancelled' });
  cancelDialog.value.close();
  menu.value.close(true);
};
defineExpose({ cancel });
</script>

<template>
  <MenuPopover
    ref="menu"
    v-model:open="open"
    chat-menu
    show-section-dividers
    :close-on-select="false"
    :menu-sections="sections"
    :label="t('INTERNAL_TASKS.EDITOR.STATE')"
    align="start"
    @action="select"
  >
    <template #trigger="{ toggle, open: isOpen }">
      <slot name="trigger" :toggle="toggle" :open="isOpen">
        <Button
          type="button"
          intent="tertiary"
          :disabled="disabled"
          :aria-label="t('INTERNAL_TASKS.EDITOR.STATE')"
          @click="toggle"
        >
          <span
            class="rounded-md px-2 py-0.5 text-xs"
            :class="
              task.status === 'blocked'
                ? 'bg-n-amber-3 text-n-amber-11'
                : 'bg-n-slate-3 text-n-slate-12'
            "
          >
            {{ t(`INTERNAL_TASKS.STATUS.${task.status.toUpperCase()}`) }}
          </span>
          <span
            class="i-lucide-chevron-down size-3 text-n-slate-11"
            aria-hidden="true"
          />
        </Button>
      </slot>
    </template>
    <template #trailing-icon="{ item }">
      <span
        v-if="item.isSelected"
        class="i-lucide-check ms-auto size-[0.9375rem]"
        aria-hidden="true"
      />
    </template>
    <template v-if="asksReason" #footer>
      <div class="flex flex-col gap-3.5 p-3.5">
        <div class="border-0 border-s-2 border-solid border-n-weak ps-3">
          <Input
            v-model="reason"
            :label="t('INTERNAL_TASKS.EDITOR.BLOCKED_REASON')"
            autofocus
            @enter="block"
          />
        </div>
        <Button
          type="button"
          intent="primary"
          :label="t('INTERNAL_TASKS.EDITOR.SAVE')"
          :disabled="!reason.trim()"
          @click="block"
        />
      </div>
    </template>
  </MenuPopover>
  <Dialog
    ref="cancelDialog"
    type="alert"
    width="sm"
    compact
    :title="t('INTERNAL_TASKS.EDITOR.CANCEL_CONFIRM')"
    :confirm-button-label="t('INTERNAL_TASKS.EDITOR.CANCEL')"
    @confirm="confirmCancel"
  />
</template>
