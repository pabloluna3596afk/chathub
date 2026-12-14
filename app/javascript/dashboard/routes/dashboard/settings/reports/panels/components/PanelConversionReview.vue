<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PanelWidgetCard from './PanelWidgetCard.vue';
import PanelScopeSummary from './PanelScopeSummary.vue';
import API from 'dashboard/api/savedReportPanels';

const props = defineProps({
  panelId: { type: [String, Number], required: true },
  original: { type: Object, required: true },
});
const emit = defineEmits(['accept']);
const { t } = useI18n();
const dialog = ref(null);
const result = ref(null);
const loading = ref(false);
const error = ref(false);
const open = async () => {
  dialog.value.open();
  result.value = null;
  loading.value = true;
  error.value = false;
  try {
    const response = await API.conversionPreview(props.panelId);
    result.value = response.data;
  } catch {
    error.value = true;
  } finally {
    loading.value = false;
  }
};
const accept = () => {
  emit('accept', result.value);
  dialog.value.close();
};
defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialog"
    :title="t('REPORT_PANELS.V2.CONVERSION')"
    :description="t('REPORT_PANELS.V2.CONVERSION_HINT')"
    :confirm-button-label="t('REPORT_PANELS.V2.CONVERT')"
    :disable-confirm-button="
      loading || error || !result || result.errors.length > 0
    "
    width="3xl"
    body-scroll
    @confirm="accept"
  >
    <Spinner v-if="loading" />
    <p
      v-if="error || result?.errors.length"
      role="alert"
      class="text-sm text-n-ruby-11"
    >
      {{ t('REPORT_PANELS.V2.CONVERSION_BLOCKED') }}
    </p>
    <div v-if="result?.definition" class="grid gap-4">
      <div
        v-for="(widget, index) in result.definition.widgets"
        :key="widget.id"
        class="grid gap-3 sm:grid-cols-2"
      >
        <section class="grid gap-2 min-w-0">
          <h3 class="text-sm font-medium text-n-slate-12">
            {{ t('REPORT_PANELS.V2.BEFORE') }}
          </h3>
          <PanelScopeSummary :panel="original" :result="result.before" />
          <PanelWidgetCard
            :widget="original.widgets[index]"
            :result="result.before.widgets[index]"
            :enable-row-navigation="false"
          />
        </section>
        <section class="grid gap-2 min-w-0">
          <h3 class="text-sm font-medium text-n-slate-12">
            {{ t('REPORT_PANELS.V2.AFTER') }}
          </h3>
          <PanelWidgetCard
            v-if="result.after"
            :widget="widget"
            :result="result.after.widgets[index]"
            :enable-row-navigation="false"
          />
          <p v-else class="text-sm text-n-slate-11">
            {{ t('REPORT_PANELS.V2.CONFIG_ERROR') }}
          </p>
        </section>
      </div>
    </div>
  </Dialog>
</template>
