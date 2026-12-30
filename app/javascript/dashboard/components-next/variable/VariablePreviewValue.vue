<script setup>
import { computed } from 'vue';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import VariablePreviewWarning from './VariablePreviewWarning.vue';
import { unknownVariablesIn, withoutUnknownVariables } from './variablePreview';

const props = defineProps({
  source: { type: String, required: true },
  value: { type: String, default: '' },
  surface: { type: String, default: 'message' },
  outcome: { type: String, default: 'empty' },
});
const { bindings, status } = useTemplateBindings(computed(() => props.surface));
const unknown = computed(() =>
  status.value === 'ready'
    ? unknownVariablesIn([props.source], bindings.value)
    : []
);
const displayed = computed(() =>
  unknown.value.length
    ? withoutUnknownVariables(props.value, unknown.value)
    : props.value || '…'
);
</script>

<template>
  <VariablePreviewWarning :expressions="unknown" :outcome="outcome" />
  {{ displayed }}
</template>
