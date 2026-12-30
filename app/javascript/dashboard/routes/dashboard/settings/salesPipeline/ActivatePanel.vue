<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { INBOX_TYPES } from 'dashboard/helper/inbox';

const props = defineProps({
  inboxes: { type: Array, default: () => [] },
  isLoading: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['activate']);
const { t } = useI18n();
const dialog = ref(null);
const selectedInboxIds = ref([]);
const whatsappInboxIds = computed(() =>
  props.inboxes
    .filter(inbox => inbox.channel_type === INBOX_TYPES.WHATSAPP)
    .map(inbox => Number(inbox.id))
);

watch(
  () => props.inboxes,
  () => {
    selectedInboxIds.value = whatsappInboxIds.value;
  },
  { immediate: true }
);

const open = () => {
  selectedInboxIds.value = whatsappInboxIds.value;
  dialog.value?.open();
};
const activate = () => emit('activate', selectedInboxIds.value.map(Number));
</script>

<template>
  <section
    class="flex flex-col gap-2 rounded-lg border border-n-weak p-4 md:p-6"
  >
    <div>
      <h2 class="text-heading-2 text-n-slate-12">
        {{ t('SALES_PIPELINE.SETTINGS.ACTIVATE.TITLE') }}
      </h2>
      <p class="mt-1 text-body-main text-n-slate-11">
        {{ t('SALES_PIPELINE.E5.ACTIVATE_BODY') }}
      </p>
    </div>
    <p v-if="error" role="alert" class="text-sm text-n-ruby-11">
      {{ error }}
    </p>
    <Button
      class="self-start"
      intent="primary"
      :label="t('SALES_PIPELINE.SETTINGS.ACTIVATE.BUTTON')"
      :disabled="isLoading"
      @click="open"
    />
    <Dialog
      ref="dialog"
      compact
      type="edit"
      :title="t('SALES_PIPELINE.SETTINGS.ACTIVATE.CHANNELS_TITLE')"
      :description="t('SALES_PIPELINE.SETTINGS.ACTIVATE.CHANNELS_HELP')"
      :confirm-button-label="t('SALES_PIPELINE.SETTINGS.ACTIVATE.BUTTON')"
      :is-loading="isLoading"
      @confirm="activate"
    >
      <ComboBox
        v-model="selectedInboxIds"
        chat-menu
        multiple
        :options="
          inboxes.map(inbox => ({ value: Number(inbox.id), label: inbox.name }))
        "
        :label="t('SALES_PIPELINE.SETTINGS.ACTIVATE.CHANNELS')"
      />
      <p class="mt-3 text-sm text-n-slate-11">
        {{ t('SALES_PIPELINE.E5.ACTIVATION_NOTE') }}
      </p>
    </Dialog>
  </section>
</template>
