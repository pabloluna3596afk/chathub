<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import PanelSelect from './PanelSelect.vue';

const props = defineProps({
  sheets: { type: Array, required: true },
  active: { type: String, required: true },
  editing: { type: Boolean, default: false },
});
const emit = defineEmits(['select', 'update', 'remove']);
const { t } = useI18n();
const dialog = ref(null);
const removeDialog = ref(null);
const name = ref('');
const creating = ref(false);
const selected = computed(() =>
  props.sheets.find(sheet => sheet.id === props.active)
);
const edit = create => {
  creating.value = create;
  name.value = create ? '' : selected.value.name;
  dialog.value.open();
};
const save = () => {
  const sheet = {
    id: creating.value ? crypto.randomUUID() : props.active,
    name: name.value.trim(),
  };
  emit(
    'update',
    creating.value
      ? [...props.sheets, sheet]
      : props.sheets.map(item => (item.id === sheet.id ? sheet : item))
  );
  emit('select', sheet.id);
  dialog.value.close();
};
</script>

<template>
  <nav
    class="flex w-full min-w-0 items-end gap-1 sm:w-auto sm:gap-2"
    :aria-label="t('PANEL_WORKSPACE.SHEETS')"
  >
    <PanelSelect
      class="min-w-0 flex-1 sm:w-48 sm:flex-none"
      :options="sheets.map(sheet => ({ value: sheet.id, label: sheet.name }))"
      :model-value="active"
      :label="t('PANEL_WORKSPACE.SHEETS')"
      @update:model-value="$emit('select', $event)"
    />
    <template v-if="editing">
      <Button
        intent="secondary"
        size="sm"
        icon="i-lucide-plus"
        :aria-label="t('PANEL_WORKSPACE.ADD_SHEET')"
        :disabled="sheets.length >= 20"
        @click="edit(true)"
      >
        <span class="hidden sm:inline">{{
          t('PANEL_WORKSPACE.ADD_SHEET')
        }}</span>
      </Button>
      <Button
        intent="tertiary"
        size="sm"
        icon="i-lucide-pencil"
        :aria-label="t('PANEL_WORKSPACE.RENAME_SHEET')"
        @click="edit(false)"
      />
      <Button
        intent="tertiary"
        size="sm"
        icon="i-lucide-trash"
        :aria-label="t('PANEL_WORKSPACE.REMOVE_SHEET')"
        :disabled="sheets.length < 2"
        @click="removeDialog.open()"
      />
    </template>
    <Dialog
      ref="dialog"
      :title="
        t(
          creating
            ? 'PANEL_WORKSPACE.ADD_SHEET'
            : 'PANEL_WORKSPACE.RENAME_SHEET'
        )
      "
      :confirm-button-label="t('REPORT_PANELS.SAVE')"
      :disable-confirm-button="!name.trim() || name.trim().length > 60"
      @confirm="save"
    >
      <Input
        v-model="name"
        :label="t('REPORT_PANELS.FIELDS.NAME')"
        :maxlength="60"
        @enter="name.trim() && name.trim().length <= 60 && save()"
      />
    </Dialog>
    <Dialog
      ref="removeDialog"
      type="alert"
      :title="t('PANEL_WORKSPACE.REMOVE_SHEET')"
      :description="t('PANEL_WORKSPACE.REMOVE_SHEET_HINT')"
      :confirm-button-label="t('PANEL_WORKSPACE.REMOVE_SHEET')"
      @confirm="
        $emit('remove', active);
        removeDialog.close();
      "
    />
  </nav>
</template>
