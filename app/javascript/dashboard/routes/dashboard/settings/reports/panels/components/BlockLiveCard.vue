<script setup>
import { computed, ref, watch } from 'vue';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import { serializePanelWidget } from '../panelDefinition';
import PanelBlockCard from './PanelBlockCard.vue';
import PanelWidgetCard from './PanelWidgetCard.vue';
const props = defineProps({
  widget: { type: Object, required: true },
  definition: { type: Object, required: true },
  editing: { type: Boolean, default: false },
  selected: { type: Boolean, default: false },
  catalog: { type: Object, required: true },
});
defineEmits(['select']);
const request = useAbortableRequest();
const result = ref(null);
const loading = ref(false);
const payload = computed(() => {
  const own = props.widget.filter_scope === 'custom';
  return {
    saved_report_panel: {
      ...props.definition,
      ...(own
        ? {
            filters: props.widget.filters,
            date_preset: props.widget.date_preset,
            custom_since: props.widget.custom_since,
            custom_until: props.widget.custom_until,
          }
        : {}),
      widgets: [serializePanelWidget(props.widget)],
    },
  };
});
const run = async () => {
  loading.value = true;
  try {
    const response = await request.run(signal =>
      SavedReportPanelsAPI.preview(payload.value, { signal })
    );
    if (response) result.value = response.data.widgets[0];
  } catch (error) {
    result.value = {
      state: error.response?.status === 403 ? 'forbidden' : 'error',
    };
  } finally {
    loading.value = request.isPending.value;
  }
};
watch(
  () => JSON.stringify(payload.value),
  (_payload, _previous, onCleanup) => {
    loading.value = true;
    result.value = null;
    const timer = setTimeout(run, 450);
    onCleanup(() => {
      clearTimeout(timer);
      request.abort();
    });
  },
  { immediate: true }
);
</script>

<template>
  <PanelBlockCard
    v-if="widget.type === 'block'"
    :widget="widget"
    :result="result"
    :loading="loading"
    :editing="editing"
    :selected="selected"
    :catalog="catalog"
    @select="$emit('select')"
    @retry="run"
  />
  <PanelWidgetCard
    v-else
    :widget="widget"
    :result="result"
    :loading="loading"
    class="md:col-span-4"
    @click="$emit('select')"
    @retry="run"
  />
</template>
