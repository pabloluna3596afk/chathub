<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Modal from 'dashboard/components/Modal.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CannedResponseAttachments from './CannedResponseAttachments.vue';
import { plainCannedContent } from './plainCannedContent';

const props = defineProps({
  cannedResponse: { type: Object, required: true },
  variableLabels: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['close']);
const { t } = useI18n();

const text = computed(() =>
  plainCannedContent(props.cannedResponse.content, props.variableLabels)
);
const files = computed(() => props.cannedResponse.files || []);
</script>

<template>
  <Modal show size="medium" @close="emit('close')">
    <div class="flex flex-col gap-3 py-5">
      <h3 class="px-4 text-heading-3 text-n-slate-12">
        {{ t('CANNED_MGMT.VIEW.TITLE') }} - {{ cannedResponse.short_code }}
      </h3>
      <p
        v-overlay-scrollbar
        class="max-h-[50dvh] overflow-y-auto whitespace-pre-wrap break-words px-4 text-sm text-n-slate-12"
        data-testid="canned-view-text"
      >
        {{ text }}
      </p>
      <CannedResponseAttachments v-if="files.length" :files="files" />
      <div class="flex justify-end px-4">
        <Button
          :label="t('CANNED_MGMT.VIEW.CLOSE')"
          variant="faded"
          color="slate"
          size="sm"
          @click="emit('close')"
        />
      </div>
    </div>
  </Modal>
</template>
