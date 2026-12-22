<script setup>
import { computed, ref, watch } from 'vue';
import { useIntersectionObserver } from '@vueuse/core';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import { previewPanelWidget } from '../panelDefinition';
import { calculationDependencies } from '../panelCalculations';
import { BLOCK_TYPES, missingStep } from '../panelBlocks';
import PanelBlockCard from './PanelBlockCard.vue';

const props = defineProps({
  widget: { type: Object, required: true },
  definition: { type: Object, required: true },
  calculations: { type: Map, default: () => new Map() },
  expanded: { type: Boolean, default: false },
  editing: { type: Boolean, default: false },
  selected: { type: Boolean, default: false },
  catalog: { type: Object, required: true },
  savedPanelId: { type: [String, Number], default: null },
  overrides: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['select', 'context']);
const PREVIEW_DELAY_MS = 450;
const element = ref(null);
const visible = ref(false);
const activated = ref(false);
useIntersectionObserver(
  element,
  ([entry]) => {
    visible.value = entry.isIntersecting;
    if (entry.isIntersecting) activated.value = true;
  },
  { rootMargin: '200px' }
);
const request = useAbortableRequest();
const result = ref(null);
const loading = ref(false);
const completedKey = ref(null);
const calculationName = computed(
  () => props.calculations.get(props.widget.block.calculation)?.name || ''
);
const cardCatalog = computed(() =>
  props.widget.block.data_source === 'calculated'
    ? {
        ...props.catalog,
        calculations: [
          props.calculations.get(props.widget.block.calculation),
        ].filter(Boolean),
      }
    : props.catalog
);
const payload = computed(() => {
  const widget = previewPanelWidget(props.widget);
  const own = widget.filter_scope === 'custom';
  const calculations =
    widget.block.data_source === 'calculated'
      ? calculationDependencies(
          widget.block.calculation,
          props.calculations
        ).map(item => ({ ...item, name: item.id }))
      : [];
  return {
    saved_report_panel: {
      ...props.definition,
      ...(own
        ? {
            filters: widget.filters,
            date_preset: widget.date_preset,
            custom_since: widget.custom_since,
            custom_until: widget.custom_until,
          }
        : {}),
      calculations,
      widgets: [widget],
    },
  };
});
const requestKey = computed(() =>
  JSON.stringify(
    props.savedPanelId
      ? {
          id: props.savedPanelId,
          widget: props.widget.id,
          overrides: props.overrides,
        }
      : payload.value
  )
);
const run = async () => {
  const key = requestKey.value;
  loading.value = true;
  try {
    const response = await request.run(signal =>
      props.savedPanelId
        ? SavedReportPanelsAPI.run(
            props.savedPanelId,
            { widget_id: props.widget.id, overrides: props.overrides },
            { signal }
          )
        : SavedReportPanelsAPI.preview(payload.value, { signal })
    );
    if (response) {
      result.value = response.data.widgets[0];
      if (props.widget.filter_scope !== 'custom' && result.value.context)
        emit('context', result.value.context);
      completedKey.value = key;
    }
  } catch (error) {
    result.value = {
      state: error.response?.status === 403 ? 'forbidden' : 'error',
    };
    completedKey.value = key;
  } finally {
    loading.value = request.isPending.value;
  }
};
watch(
  [requestKey, visible],
  ([key, inView], _previous, onCleanup) => {
    if (
      !inView ||
      props.widget.block.kind === 'text' ||
      missingStep(props.widget) ||
      completedKey.value === key
    )
      return;
    loading.value = true;
    const timer = setTimeout(run, PREVIEW_DELAY_MS);
    onCleanup(() => {
      clearTimeout(timer);
      request.abort();
      loading.value = false;
    });
  },
  { immediate: true }
);
const frameClass = computed(() => {
  const kind = props.widget.block.kind;
  if (props.expanded) {
    const heights = { text: 'min-h-12', number: 'min-h-36' };
    return [heights[kind] || 'min-h-64'];
  }
  const heights = { text: 'min-h-12', number: 'min-h-36' };
  return [
    BLOCK_TYPES.find(type => type.kind === kind).span,
    heights[kind] || 'min-h-64',
  ];
});
</script>

<template>
  <div
    ref="element"
    class="flex min-w-0 flex-col"
    :class="frameClass"
    :data-block-id="widget.id"
  >
    <PanelBlockCard
      v-if="activated || selected"
      :widget="widget"
      :result="result"
      :loading="loading"
      :editing="editing"
      :expanded="expanded"
      :selected="selected"
      :catalog="cardCatalog"
      :calculation-name="calculationName"
      @select="$emit('select')"
      @retry="run"
    />
    <div
      v-else
      class="h-full rounded-xl border border-n-weak bg-n-solid-1 p-3 text-start text-sm text-n-slate-11"
    >
      {{ widget.title }}
    </div>
  </div>
</template>
