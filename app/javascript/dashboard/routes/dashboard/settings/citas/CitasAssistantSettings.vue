<script setup>
import { ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import AssistantAPI from 'dashboard/api/captain/assistant';
import CaptainInboxesAPI from 'dashboard/api/captain/inboxes';
import { useStore } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import AssistantAppointmentsForm from 'dashboard/components-next/captain/pageComponents/assistant/settings/AssistantAppointmentsForm.vue';
import CalendarAITrial from './CalendarAITrial.vue';

const props = defineProps({
  assistants: { type: Array, required: true },
  loading: Boolean,
  resources: { type: Array, default: () => [] },
});
const emit = defineEmits(['dirty', 'updated']);
const { t } = useI18n();
const route = useRoute();
const store = useStore();
const selected = ref(
  Number(route.query.assistant) || props.assistants[0]?.id || ''
);
watch(
  () => props.assistants,
  values => {
    if (!selected.value && values.length) selected.value = values[0].id;
  }
);
const assistant = ref(null);
const form = ref(null);
const error = ref('');
const assistantRequest = useAbortableRequest();
const dirty = ref(false);
const loadFailed = ref(false);
const loadAssistant = async id => {
  if (!id) return;
  assistant.value = null;
  error.value = '';
  loadFailed.value = false;
  try {
    const response = await assistantRequest.run(() => AssistantAPI.show(id));
    if (response) assistant.value = response.data;
  } catch {
    loadFailed.value = true;
    error.value = t('APPOINTMENTS_SETUP.ERROR');
  }
};
watch(selected, loadAssistant, { immediate: true });
let pendingSave = null;
const persist = async ({ inboxChanges, onSaved, ...payload }) => {
  error.value = '';
  try {
    const updated = await store.dispatch('captainAssistants/update', {
      id: selected.value,
      ...payload,
    });
    await Promise.all(
      inboxChanges.map(change =>
        CaptainInboxesAPI.updateAppointments({
          assistantId: selected.value,
          ...change,
        })
      )
    );
    assistant.value = updated;
    onSaved();
    emit('updated');
  } catch {
    error.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  }
};
const update = payload => {
  pendingSave = persist(payload);
};
defineExpose({
  save: () => {
    pendingSave = null;
    form.value?.save();
    return pendingSave;
  },
  discard: () => form.value?.discard(),
});
</script>

<template>
  <div class="flex flex-col gap-3">
    <p v-if="loading" class="m-0 text-body-main text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.LOADING') }}
    </p>
    <p
      v-else-if="!assistants.length"
      class="m-0 text-body-main text-n-slate-11"
    >
      {{ $t('APPOINTMENTS_SETUP.NO_ASSISTANT') }}
    </p>
    <ComboBox
      v-else
      v-model="selected"
      :options="assistants.map(item => ({ value: item.id, label: item.name }))"
      :label="$t('APPOINTMENTS_SETUP.AI')"
      :disabled="dirty"
      :allow-deselect="false"
    />
    <p
      v-if="assistantRequest.isPending.value"
      role="status"
      class="m-0 text-body-main text-n-slate-11"
    >
      {{ $t('APPOINTMENTS_SETUP.LOADING') }}
    </p>
    <p v-if="error" role="alert" class="m-0 text-body-main text-n-ruby-11">
      {{ error }}
      <Button
        v-if="loadFailed"
        type="button"
        intent="secondary"
        :label="$t('APPOINTMENTS_SETUP.RETRY')"
        @click="loadAssistant(selected)"
      />
    </p>
    <div v-if="assistant" class="grid min-w-0 items-start gap-3 xl:grid-cols-2">
      <AssistantAppointmentsForm
        v-if="assistant"
        :key="assistant.id"
        ref="form"
        :assistant="assistant"
        external-save
        @submit="update"
        @dirty="
          dirty = $event;
          emit('dirty', $event);
        "
      />
      <CalendarAITrial :key="assistant.id" :resources="resources" />
    </div>
  </div>
</template>
