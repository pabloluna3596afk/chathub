<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { stripInlineBase64Images } from 'dashboard/helper/editorHelper';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  embedded: { type: Boolean, default: false },
  messageSignature: {
    type: String,
    default: '',
  },
});

const emit = defineEmits(['updateSignature', 'save']);

const { t } = useI18n();
const signature = ref(props.messageSignature ?? '');
watch(
  () => props.messageSignature ?? '',
  newValue => {
    signature.value = newValue;
  }
);

const updateSignature = () => {
  const { sanitizedContent, hasInlineImages } = stripInlineBase64Images(
    signature.value || ''
  );
  signature.value = sanitizedContent.trim();
  if (hasInlineImages) {
    useAlert(
      t('PROFILE_SETTINGS.FORM.MESSAGE_SIGNATURE_SECTION.INLINE_IMAGE_WARNING')
    );
  }
  emit('updateSignature', signature.value);
  return signature.value;
};
const hasChanges = computed(
  () => signature.value !== (props.messageSignature ?? '')
);
defineExpose({
  hasChanges,
  prepare: updateSignature,
  reset: () => {
    signature.value = props.messageSignature ?? '';
  },
});
</script>

<template>
  <form
    class="flex flex-col gap-6"
    @submit.prevent="embedded ? emit('save') : updateSignature()"
  >
    <WootMessageEditor
      id="message-signature-input"
      v-model="signature"
      class="message-editor static-editor-menubar h-[10rem] !px-3"
      is-format-mode
      :placeholder="$t('PROFILE_SETTINGS.FORM.MESSAGE_SIGNATURE.PLACEHOLDER')"
      channel-type="Context::MessageSignature"
      :enable-suggestions="false"
    />
    <div v-if="!embedded">
      <NextButton
        type="submit"
        :label="$t('PROFILE_SETTINGS.FORM.MESSAGE_SIGNATURE_SECTION.BTN_TEXT')"
      />
    </div>
  </form>
</template>
