<script setup>
import { nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { toPng } from 'html-to-image';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  show: { type: Boolean, default: false },
  slideElement: { type: Object, default: null },
  year: { type: [Number, String], default: '' },
});
const emit = defineEmits(['close']);
const { t } = useI18n();
const dialog = ref(null);
const image = ref('');
const isGenerating = ref(false);
const hasError = ref(false);
let generation = 0;

const generateImage = async () => {
  generation += 1;
  const requestedGeneration = generation;
  isGenerating.value = true;
  hasError.value = false;
  try {
    const result = await toPng(props.slideElement, {
      pixelRatio: 2,
      fontEmbedCSS: '',
    });
    if (generation === requestedGeneration) image.value = result;
  } catch {
    if (generation === requestedGeneration) hasError.value = true;
  } finally {
    if (generation === requestedGeneration) isGenerating.value = false;
  }
};
const download = () => {
  const link = document.createElement('a');
  link.href = image.value;
  link.download = `resumen-${props.year}.png`;
  link.click();
};
watch(
  () => props.show,
  async show => {
    if (!show) {
      generation += 1;
      dialog.value?.close();
      return;
    }
    image.value = '';
    await nextTick();
    dialog.value?.open();
    await generateImage();
  }
);
</script>

<template>
  <Dialog
    ref="dialog"
    width="xl"
    body-scroll
    :title="t('YEAR_IN_REVIEW.SHARE_MODAL.TITLE')"
    @close="emit('close')"
  >
    <p v-if="isGenerating" role="status" class="m-0 text-sm text-n-slate-11">
      {{ t('YEAR_IN_REVIEW.SHARE_MODAL.PREPARING') }}
    </p>
    <p v-else-if="hasError" role="alert" class="m-0 text-sm text-n-ruby-11">
      {{ t('YEAR_IN_REVIEW.SUMMARY.IMAGE_ERROR') }}
    </p>
    <img
      v-else-if="image"
      :src="image"
      :alt="t('YEAR_IN_REVIEW.SUMMARY.TITLE', { year })"
      class="w-full h-auto rounded-lg"
    />
    <template #footer>
      <div class="flex justify-end gap-3">
        <Button
          type="button"
          intent="secondary"
          :label="t('YEAR_IN_REVIEW.CLOSE')"
          @click="dialog.close()"
        />
        <Button
          v-if="hasError"
          type="button"
          intent="primary"
          :label="t('YEAR_IN_REVIEW.SUMMARY.RETRY')"
          @click="generateImage"
        />
        <Button
          v-else
          type="button"
          intent="primary"
          :disabled="!image || isGenerating"
          :label="t('YEAR_IN_REVIEW.SHARE_MODAL.DOWNLOAD')"
          @click="download"
        />
      </div>
    </template>
  </Dialog>
</template>
