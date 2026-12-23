<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import PanelSelect from './PanelSelect.vue';

const props = defineProps({
  sharing: { type: Object, required: true },
  options: { type: Object, default: () => ({ teams: [], agents: [] }) },
});
const emit = defineEmits(['update']);
const { t } = useI18n();
const dialog = ref(null);
const draft = ref({ mode: 'admins' });
const modes = computed(() =>
  ['admins', 'account', 'teams', 'agents'].map(value => ({
    value,
    label: t(`PANEL_WORKSPACE.MODES.${value}`),
  }))
);
const recipients = computed(() => props.options[draft.value.mode] || []);
const recipientKey = computed(() =>
  draft.value.mode === 'teams' ? 'team_ids' : 'agent_ids'
);
const invalid = computed(
  () =>
    ['teams', 'agents'].includes(draft.value.mode) &&
    !draft.value[recipientKey.value]?.length
);
const toggle = id => {
  const key = recipientKey.value;
  const ids = draft.value[key] || [];
  draft.value[key] = ids.includes(id)
    ? ids.filter(value => value !== id)
    : [...ids, id];
};
const open = () => {
  draft.value = JSON.parse(JSON.stringify(props.sharing));
  // People or teams that no longer exist cannot be unticked, so they are left out here.
  const available = new Set(recipients.value.map(item => item.id));
  if (draft.value[recipientKey.value])
    draft.value[recipientKey.value] = draft.value[recipientKey.value].filter(
      id => available.has(id)
    );
  dialog.value.open();
};
const save = () => {
  emit('update', draft.value);
  dialog.value.close();
};
defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialog"
    :title="t('PANEL_WORKSPACE.SHARE')"
    :description="t('PANEL_WORKSPACE.SHARE_HINT')"
    :confirm-button-label="t('PANEL_WORKSPACE.APPLY')"
    :disable-confirm-button="invalid"
    body-scroll
    @confirm="save"
  >
    <div class="grid gap-4">
      <PanelSelect
        :model-value="draft.mode"
        :options="modes"
        :label="t('PANEL_WORKSPACE.ACCESS')"
        @update:model-value="draft = { mode: $event }"
      />
      <fieldset
        v-if="['teams', 'agents'].includes(draft.mode)"
        class="-mx-2.5 my-0 grid max-h-72 min-w-0 overflow-auto border-0 p-0"
      >
        <legend class="sr-only">
          {{ t(`PANEL_WORKSPACE.MODES.${draft.mode}`) }}
        </legend>
        <label
          v-for="recipient in recipients"
          :key="recipient.id"
          class="flex min-h-8 min-w-0 cursor-pointer items-center gap-2 rounded-md px-2.5 py-1 text-[0.8125rem] leading-4 hover:bg-n-alpha-2"
        >
          <Checkbox
            class="shrink-0"
            :model-value="!!draft[recipientKey]?.includes(recipient.id)"
            @change="toggle(recipient.id)"
          />
          <span class="break-words">{{ recipient.name }}</span>
        </label>
        <p v-if="!recipients.length" class="m-0 px-2.5 text-sm text-n-slate-11">
          {{ t('PANEL_WORKSPACE.NO_RECIPIENTS') }}
        </p>
      </fieldset>
      <p class="m-0 text-sm text-n-slate-11">
        {{ t('PANEL_SIMPLE.SHARE_AUTO') }}
      </p>
    </div>
  </Dialog>
</template>
