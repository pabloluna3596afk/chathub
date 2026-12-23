<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';

const props = defineProps({
  stage: { type: Object, default: null },
  isLoading: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['save']);
const { t } = useI18n();
const dialog = ref(null);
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
defineExpose({ open, close: () => dialog.value?.close() });
</script>

<template>
  <Dialog
    ref="dialog"
    type="edit"
    :title="
      stage
        ? t('SALES_PIPELINE.SETTINGS.STAGE_FORM.EDIT_TITLE')
        : t('SALES_PIPELINE.SETTINGS.STAGE_FORM.ADD_TITLE')
    "
    :confirm-button-label="t('SALES_PIPELINE.SETTINGS.SAVE')"
    :disable-confirm-button="!valid"
    :is-loading="isLoading"
    :show-confirm-button="false"
    :show-cancel-button="false"
    @confirm="save"
  >
    <div class="flex flex-col gap-4">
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
            class="flex size-10 items-center justify-center rounded-full focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-brand"
            :class="item.surface"
            @click="color = item.key"
          >
            <span class="size-4 rounded-full" :class="item.dot" />
          </button>
        </div>
      </fieldset>
      <div class="flex flex-col gap-2 rounded-lg bg-n-surface-2 p-3">
        <label
          class="flex items-center justify-between gap-2 text-sm text-n-slate-12"
        >
          <span>{{ t('SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_LABEL') }}</span>
          <Switch v-model="staleEnabled" />
        </label>
        <Input
          v-if="staleEnabled"
          v-model="staleDays"
          type="number"
          min="1"
          max="90"
          :label="t('SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_DAYS')"
        />
        <p v-else class="text-sm text-n-slate-11">
          {{ t('SALES_PIPELINE.SETTINGS.STAGES.STALE_OFF') }}
        </p>
      </div>
      <p v-if="error" role="alert" class="text-sm text-n-ruby-11">
        {{ error }}
      </p>
      <div class="flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
        <Button
          intent="tertiary"
          :label="t('SALES_PIPELINE.SETTINGS.CANCEL')"
          :disabled="isLoading"
          @click="dialog.close()"
        />
        <Button
          intent="primary"
          :label="t('SALES_PIPELINE.SETTINGS.SAVE')"
          :disabled="!valid || isLoading"
          :is-loading="isLoading"
          @click="save"
        />
      </div>
    </div>
  </Dialog>
</template>
