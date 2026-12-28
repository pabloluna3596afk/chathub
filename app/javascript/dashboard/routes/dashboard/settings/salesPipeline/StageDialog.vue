<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';

const props = defineProps({
  stage: { type: Object, default: null },
  isLoading: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['save']);
const { t } = useI18n();
const dialog = ref(null);
const leaveGuard = ref(null);
const isOpen = ref(false);
const name = ref('');
const color = ref('blue');
const staleEnabled = ref(false);
const staleDays = ref(7);
const colors = [
  { key: 'slate', surface: 'bg-n-slate-3', dot: 'bg-n-slate-9' },
  { key: 'blue', surface: 'bg-n-blue-3', dot: 'bg-n-blue-9' },
  { key: 'iris', surface: 'bg-n-iris-3', dot: 'bg-n-iris-9' },
  { key: 'amber', surface: 'bg-n-amber-3', dot: 'bg-n-amber-9' },
  { key: 'teal', surface: 'bg-n-teal-3', dot: 'bg-n-teal-9' },
  { key: 'ruby', surface: 'bg-n-ruby-3', dot: 'bg-n-ruby-9' },
];
const valid = computed(
  () =>
    name.value.trim().length > 0 &&
    name.value.trim().length <= 40 &&
    (!staleEnabled.value ||
      (Number.isInteger(Number(staleDays.value)) &&
        Number(staleDays.value) >= 1 &&
        Number(staleDays.value) <= 90))
);
watch(
  () => props.stage,
  stage => {
    name.value = stage?.name || '';
    color.value = stage?.color || 'blue';
    staleEnabled.value = Boolean(stage?.staleAfterDays);
    staleDays.value = stage?.staleAfterDays || 7;
  },
  { immediate: true }
);
const open = stage => {
  name.value = stage?.name || '';
  color.value = stage?.color || 'blue';
  staleEnabled.value = Boolean(stage?.staleAfterDays);
  staleDays.value = stage?.staleAfterDays || 7;
  isOpen.value = true;
  dialog.value?.open();
};
const save = () => {
  if (!valid.value) return;
  emit('save', {
    name: name.value.trim(),
    color: color.value,
    stale_after_days: staleEnabled.value ? Number(staleDays.value) : null,
  });
};
defineExpose({
  open,
  close: () => {
    isOpen.value = false;
    dialog.value?.close();
  },
});
</script>

<template>
  <Dialog
    ref="dialog"
    :before-close="() => leaveGuard.requestLeave()"
    compact
    type="edit"
    :title="
      stage
        ? t('SALES_PIPELINE.SETTINGS.STAGE_FORM.EDIT_TITLE')
        : t('SALES_PIPELINE.SETTINGS.STAGE_FORM.ADD_TITLE')
    "
    :confirm-button-label="t('SALES_PIPELINE.SETTINGS.SAVE')"
    :disable-confirm-button="!valid"
    :is-loading="isLoading"
    @close="isOpen = false"
    @confirm="save"
  >
    <div class="flex flex-col gap-3">
      <Input
        v-model="name"
        :label="t('SALES_PIPELINE.SETTINGS.STAGE_FORM.NAME')"
        :message="
          name.length > 40
            ? t('SALES_PIPELINE.SETTINGS.STAGE_FORM.NAME_LIMIT')
            : ''
        "
        :message-type="name.length > 40 ? 'error' : 'info'"
      />
      <fieldset class="flex flex-col gap-2">
        <legend class="text-sm font-medium text-n-slate-12">
          {{ t('SALES_PIPELINE.SETTINGS.STAGE_FORM.COLOR') }}
        </legend>
        <div class="flex flex-wrap gap-2">
          <button
            v-for="item in colors"
            :key="item.key"
            type="button"
            role="radio"
            :aria-checked="color === item.key"
            :aria-label="t(`SALES_PIPELINE.SETTINGS.COLORS.${item.key}`)"
            class="relative flex size-6 items-center justify-center rounded-full before:absolute before:-inset-1 before:content-[''] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-brand"
            :class="[
              item.surface,
              color === item.key ? 'ring-1 ring-n-slate-11' : '',
            ]"
            @click="color = item.key"
          >
            <span class="size-3 shrink-0 rounded-full" :class="item.dot" />
          </button>
        </div>
      </fieldset>
      <div class="flex flex-col gap-3 pt-2">
        <label
          class="ms-3 flex items-center gap-2 border-s-2 border-n-weak ps-3 text-sm text-n-slate-12"
        >
          <Checkbox v-model="staleEnabled" class="shrink-0" />
          <span>{{ t('SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_LABEL') }}</span>
        </label>
        <p class="m-0 text-xs text-n-slate-11">
          {{ t('SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_HELP') }}
        </p>
        <div
          v-if="staleEnabled"
          class="ms-3 flex items-center gap-2 border-s-2 border-n-weak ps-3 text-sm text-n-slate-12"
        >
          <span aria-hidden="true">
            {{ t('SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_AFTER') }}
          </span>
          <Input
            v-model="staleDays"
            type="number"
            min="1"
            max="90"
            class="w-16 shrink-0"
            :aria-label="t('SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_DAYS')"
          />
          <span aria-hidden="true">
            {{ t('SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_UNIT') }}
          </span>
        </div>
      </div>
      <p v-if="error" role="alert" class="text-sm text-n-ruby-11">
        {{ error }}
      </p>
    </div>
  </Dialog>
  <UnsavedChangesGuard
    ref="leaveGuard"
    :has-unsaved-changes="
      isOpen &&
      (name !== (props.stage?.name || '') ||
        color !== (props.stage?.color || 'blue') ||
        staleEnabled !== Boolean(props.stage?.staleAfterDays) ||
        (staleEnabled &&
          Number(staleDays) !== (props.stage?.staleAfterDays || 7)))
    "
  />
</template>
