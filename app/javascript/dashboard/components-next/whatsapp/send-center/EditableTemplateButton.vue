<script setup>
import { computed } from 'vue';
import EditableBody from './EditableBody.vue';

const props = defineProps({
  index: { type: Number, required: true },
  template: { type: Object, required: true },
  params: { type: [Object, Array], default: () => ({}) },
  values: { type: [Object, Array], default: null },
  labelFor: { type: Function, required: true },
  variablesStatus: { type: String, default: 'ready' },
  systemVariables: { type: Array, default: () => [] },
  bindings: { type: Array, default: () => [] },
  catalogStatus: { type: String, default: 'loading' },
  attempted: { type: Boolean, default: false },
});
const emit = defineEmits(['change', 'advance', 'hint']);
const button = computed(
  () =>
    props.template.components?.find(component => component.type === 'BUTTONS')
      ?.buttons[props.index]
);
const fieldValues = index => ({
  1: props.params[index]?.parameter?.includes('{{')
    ? (props.values?.[index]?.parameter ?? '')
    : (props.params[index]?.parameter ?? ''),
});
</script>

<template>
  <span class="flex min-w-0 flex-col items-center gap-1">
    <span>{{ button.text }}</span>
    <EditableBody
      v-if="params[index]"
      :text="button.type === 'URL' ? button.url : '{{1}}'"
      :values="fieldValues(index)"
      :expressions="{ 1: params[index].parameter }"
      :label-for="key => labelFor(key, index)"
      :system-variables="systemVariables"
      :variables-status="variablesStatus"
      :autofocus="false"
      :bindings="bindings"
      :catalog-status="catalogStatus"
      :attempted="attempted"
      @change="(_key, value) => emit('change', index, value)"
      @select="(_key, expression) => emit('change', index, expression)"
      @advance="emit('advance', $event)"
      @hint="emit('hint', $event)"
    />
  </span>
</template>
