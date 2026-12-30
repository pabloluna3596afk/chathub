<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import WhatsAppText from './WhatsAppText';
import TemplateDataField from './TemplateDataField.vue';
import { useI18n } from 'vue-i18n';
import { bodySegments } from './helpers';
import {
  unknownVariablesIn,
  withoutUnknownVariables,
} from 'dashboard/components-next/variable/variablePreview';

const props = defineProps({
  autofocus: { type: Boolean, default: true },
  bindings: { type: Array, default: () => [] },
  catalogStatus: { type: String, default: 'loading' },
  text: { type: String, required: true },
  values: { type: Object, default: () => ({}) },
  expressions: { type: Object, default: () => ({}) },
  labelFor: { type: Function, required: true },
  invalidKeys: { type: Array, default: () => [] },
  attempted: { type: Boolean, default: false },
  systemVariables: { type: Array, default: () => [] },
  variablesStatus: { type: String, default: 'ready' },
  variableFilter: { type: Function, default: () => true },
});
const emit = defineEmits(['change', 'select', 'advance', 'hint']);
const { t } = useI18n();
const root = ref(null);
const focusedKey = ref('');

const keys = computed(() => [
  ...new Set(
    bodySegments(props.text)
      .filter(part => part.key)
      .map(part => part.key)
  ),
]);
const label = key => props.labelFor(key, keys.value.indexOf(key));
const unknown = key =>
  props.catalogStatus === 'ready'
    ? unknownVariablesIn([props.expressions[key]], props.bindings)
    : [];
const displayed = key =>
  withoutUnknownVariables(String(props.values[key] ?? ''), unknown(key));
const isMissing = key =>
  props.invalidKeys.includes(key) || !String(props.values[key] || '').trim();
const missingLabels = computed(() => keys.value.filter(isMissing).map(label));
const options = computed(() =>
  props.systemVariables.filter(props.variableFilter)
);
const revealField = event =>
  event.target.scrollIntoView?.({ block: 'nearest', inline: 'nearest' });
const hint = computed(() => {
  const key = focusedKey.value;
  if (!key) return '';
  if (unknown(key).length) return t('VARIABLE_PICKER.UNKNOWN');
  return (
    options.value.find(option => option.expression === props.expressions[key])
      ?.label || label(key)
  );
});
watch(hint, value => emit('hint', value));
const focusField = (part, event) => {
  revealField(event);
  focusedKey.value = part.key;
};

watch(
  () => props.values,
  async () => {
    await nextTick();
    root.value
      ?.querySelector('textarea:focus')
      ?.scrollIntoView?.({ block: 'nearest', inline: 'nearest' });
  },
  { deep: true }
);
watch(
  () => props.text,
  async () => {
    await nextTick();
    // Focus the first field only where there is a physical keyboard: on touch screens it
    // would open the on-screen keyboard every time a template is selected.
    if (!props.autofocus) return;
    if (!window.matchMedia?.('(hover: hover) and (pointer: fine)')?.matches)
      return;
    root.value?.querySelector('textarea')?.focus({ preventScroll: true });
  },
  { immediate: true }
);
defineExpose({ missingLabels });
</script>

<template>
  <div ref="root" data-testid="editable-body">
    <WhatsAppText :text="text">
      <template #field="{ key }">
        <TemplateDataField
          :value="displayed(key)"
          :unknown="unknown(key).length > 0"
          :expression="expressions[key] || ''"
          :label="label(key)"
          :placeholder="label(key)"
          :missing="isMissing(key)"
          :attempted="attempted"
          :options="options"
          :status="variablesStatus"
          @change="emit('change', key, $event)"
          @select="emit('select', key, $event)"
          @advance="emit('advance', $event)"
          @focus="focusField({ key }, $event)"
          @leave="focusedKey = ''"
        />
      </template>
    </WhatsAppText>
  </div>
</template>
