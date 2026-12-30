<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { getTemplateKey } from 'dashboard/helper/templateHelper';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import WhatsAppTemplateParser from 'dashboard/components-next/whatsapp/WhatsAppTemplateParser.vue';

const props = defineProps({
  templates: { type: Array, default: () => [] },
  hasInbox: { type: Boolean, default: false },
  inboxId: { type: [Number, String], default: null },
});
const emit = defineEmits(['mediaUploadState']);
const templateId = defineModel('templateId', {
  type: [Number, String],
  default: null,
});
const processedParams = defineModel('processedParams', {
  type: Object,
  default: () => ({}),
});
const { t } = useI18n();
const parser = ref(null);
defineExpose({
  cancelUpload: () => parser.value?.cancelMediaUpload(),
});
const { defaultValues } = useTemplateBindings('campaign');
const templateOptions = computed(() =>
  props.templates.map(template => ({
    value: getTemplateKey(template),
    label: `${template.name.replace(/_/g, ' ')} (${template.language})`,
  }))
);
const selectedTemplate = computed(() =>
  props.templates.find(
    template => getTemplateKey(template) === templateId.value
  )
);
const handleTemplateChange = value => {
  processedParams.value = {};
  templateId.value = value;
};
</script>

<template>
  <ComboBox
    id="campaign-template"
    :aria-label="t('CAMPAIGN.WHATSAPP.FORM.TEMPLATE.SELECT.LABEL')"
    :model-value="templateId"
    :options="templateOptions"
    :placeholder="t('CAMPAIGN.WHATSAPP.FORM.TEMPLATE.SELECT.PLACEHOLDER')"
    :empty-state="
      t(
        hasInbox
          ? 'CAMPAIGN.WHATSAPP.FORM.TEMPLATE.NO_TEMPLATES'
          : 'CAMPAIGN.WHATSAPP.FORM.TEMPLATE.EMPTY_STATE'
      )
    "
    @update:model-value="handleTemplateChange"
  />
  <WhatsAppTemplateParser
    v-if="selectedTemplate"
    :key="templateId"
    ref="parser"
    v-model="processedParams"
    :template="selectedTemplate"
    :default-values="defaultValues"
    :media-inbox-id="inboxId"
    variable-surface="campaign"
    compact
    @media-upload-state="emit('mediaUploadState', $event)"
  >
    <template #preview><span class="hidden" aria-hidden="true" /></template>
    <template #header-fields />
    <template #body-fields />
    <template #button-fields />
  </WhatsAppTemplateParser>
</template>
