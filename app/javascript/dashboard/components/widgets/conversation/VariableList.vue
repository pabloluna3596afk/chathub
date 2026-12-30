<script setup>
import VariablePicker from 'dashboard/components-next/variable-picker/VariablePicker.vue';

defineProps({
  caretPosition: { type: Object, default: null },
  searchKey: { type: String, default: '' },
  context: { type: String, default: 'message' },
  bindings: { type: Array, default: null },
  filter: { type: Function, default: () => true },
});
const emit = defineEmits(['selectVariable', 'close', 'removeTrigger']);
</script>

<template>
  <VariablePicker
    mode="read"
    presentation="caret"
    :surface="context"
    :bindings="bindings"
    :filter="filter"
    :caret-position="caretPosition"
    :search-key="searchKey"
    @select="emit('selectVariable', $event.expression.slice(3, -3))"
    @close="emit('close')"
    @remove-trigger="emit('removeTrigger')"
  />
</template>
