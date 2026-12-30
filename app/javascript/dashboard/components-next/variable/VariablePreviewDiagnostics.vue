<script setup>
import { computed } from 'vue';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import { unknownVariablesIn } from './variablePreview';
import VariablePreviewWarning from './VariablePreviewWarning.vue';

const props = defineProps({
  texts: { type: Array, required: true },
  surface: { type: String, default: 'message' },
  outcome: { type: String, default: 'empty' },
});
const { bindings, status } = useTemplateBindings(computed(() => props.surface));
const unknown = computed(() =>
  status.value === 'ready'
    ? unknownVariablesIn(props.texts, bindings.value)
    : []
);
</script>

<template>
  <VariablePreviewWarning :expressions="unknown" :outcome="outcome" />
</template>
