<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import PanelSelect from './PanelSelect.vue';
import { PANEL_CONTROL_CLASS } from '../panelStyles';
import { calculationType } from '../panelCalculations';

const props = defineProps({
  definition: { type: Object, required: true },
  catalog: { type: Object, required: true },
  definitions: { type: Array, required: true },
});
const emit = defineEmits([
  'update:definitions',
  'update:draft',
  'saved',
  'close',
]);
const { t } = useI18n();
const draft = ref(JSON.parse(JSON.stringify(props.definition)));
watch(draft, value => emit('update:draft', JSON.parse(JSON.stringify(value))), {
  deep: true,
});
const removeDialog = ref(null);
const validation = ref('');
const text = key => t(`PANEL_CALCULATIONS.${key}`);
const operands = computed(() => [
  ...(draft.value?.scope === 'record'
    ? (props.catalog.attributes || [])
        .filter(field => ['number', 'currency', 'percent'].includes(field.type))
        .map(field => ({
          value: `attribute_id:${field.id}`,
          label: field.label,
          tag: field.unit || text(`TYPES.${field.type}`),
        }))
    : Object.keys(props.catalog.metrics || {}).map(metric => ({
        value: `metric:${metric}`,
        label: t(`PANEL_BLOCKS.CALCULATIONS.${metric}`),
      }))),
  ...props.definitions
    .filter(
      item => item.id !== draft.value?.id && item.scope === draft.value?.scope
    )
    .map(item => ({ value: `ref:${item.id}`, label: item.name })),
  ...(draft.value?.scope === 'metric'
    ? props.definitions
        .filter(item => item.scope === 'record')
        .flatMap(item =>
          ['sum', 'avg', 'min', 'max'].map(operation => ({
            value: `aggregate:${item.id}:${operation}`,
            label: `${t(`PANEL_BLOCKS.OPERATIONS.${operation}`)} · ${item.name}`,
          }))
        )
    : []),
  { value: 'value:0', label: text('CONSTANT') },
]);
const operandKey = value => {
  const [key] = Object.keys(value);
  if (key === 'aggregate')
    return `aggregate:${value.aggregate.ref}:${value.aggregate.operation}`;
  return key === 'value' ? 'value:0' : `${key}:${value[key]}`;
};
const chooseOperand = (side, value) => {
  const [key, id, operation] = value.split(':');
  if (key === 'aggregate') {
    draft.value.expression[side] = { aggregate: { ref: id, operation } };
    return;
  }
  draft.value.expression[side] = { [key]: key === 'value' ? 0 : id };
};
const result = computed(() => {
  if (!draft.value) return null;
  try {
    return calculationType(
      draft.value,
      [
        ...props.definitions.filter(item => item.id !== draft.value.id),
        draft.value,
      ],
      props.catalog
    );
  } catch (error) {
    return { error: error.message };
  }
});
const save = () => {
  if (!draft.value.name.trim() || draft.value.name.length > 120) {
    validation.value = 'invalid_name';
    return;
  }
  if (result.value.error) {
    validation.value = result.value.error;
    return;
  }
  const definitions = [
    ...props.definitions.filter(item => item.id !== draft.value.id),
    JSON.parse(JSON.stringify(draft.value)),
  ];
  try {
    definitions.forEach(item =>
      calculationType(item, definitions, props.catalog)
    );
    emit('update:definitions', definitions);
    emit('saved', JSON.parse(JSON.stringify(draft.value)));
  } catch (error) {
    validation.value = error.message;
  }
};
const remove = () => {
  emit(
    'update:definitions',
    props.definitions.filter(item => item.id !== draft.value.id)
  );
  removeDialog.value.close();
  emit('close');
};
const used = item =>
  props.definitions.some(other =>
    ['left', 'right'].some(
      side =>
        other.expression[side].ref === item.id ||
        other.expression[side].aggregate?.ref === item.id
    )
  );
</script>

<template>
  <form
    class="grid min-w-0 gap-2 [&_label]:!text-[0.8125rem] [&_label]:!leading-4 [&_label]:!font-normal"
    data-testid="calculation-editor"
    @submit.prevent="save"
  >
    <h2 class="m-0 text-[0.8125rem] leading-4 font-medium">
      {{ text(draft.scope === 'record' ? 'RECORD' : 'METRIC') }}
    </h2>
    <Input
      v-model="draft.name"
      :custom-input-class="PANEL_CONTROL_CLASS"
      size="sm"
      :label="text('NAME')"
      maxlength="120"
      autofocus
    />
    <template v-for="side in ['left', 'right']" :key="side">
      <PanelSelect
        :label="text(side === 'left' ? 'LEFT' : 'RIGHT')"
        :options="operands"
        :model-value="operandKey(draft.expression[side])"
        :search="operands.length > 6"
        @update:model-value="chooseOperand(side, $event)"
      />
      <Input
        v-if="Object.hasOwn(draft.expression[side], 'value')"
        :custom-input-class="PANEL_CONTROL_CLASS"
        size="sm"
        type="number"
        :label="text('CONSTANT')"
        :model-value="draft.expression[side].value"
        @update:model-value="draft.expression[side].value = Number($event)"
      />
      <PanelSelect
        v-if="side === 'left'"
        :label="text('OPERATOR')"
        :options="
          (catalog.operators || []).map(value => ({
            value,
            label: text(`OPERATORS.${value}`),
          }))
        "
        :model-value="draft.expression.operator"
        @update:model-value="draft.expression.operator = $event"
      />
    </template>
    <p class="m-0 text-xs text-n-slate-11" aria-live="polite">
      {{
        result?.error
          ? text(`ERRORS.${result.error}`)
          : text('RESULT') +
            ': ' +
            (['number', 'percent'].includes(result?.unit)
              ? text(`TYPES.${result.unit}`)
              : result?.unit)
      }}
    </p>
    <p class="m-0 text-xs text-n-slate-11">{{ text('ZERO_HINT') }}</p>
    <p v-if="validation" role="alert" class="m-0 text-sm text-n-ruby-11">
      {{ text(`ERRORS.${validation}`) }}
    </p>
    <div class="flex flex-wrap gap-2 border-t border-n-weak pt-1.5">
      <Button
        :class="PANEL_CONTROL_CLASS"
        intent="primary"
        size="sm"
        :label="text('SAVE')"
        type="submit"
      />
      <Button
        :class="PANEL_CONTROL_CLASS"
        type="button"
        intent="secondary"
        size="sm"
        :label="text('CANCEL')"
        @click="emit('close')"
      />
    </div>
    <div
      v-if="definitions.some(item => item.id === draft.id)"
      class="border-t border-n-weak pt-1.5"
    >
      <Button
        :class="PANEL_CONTROL_CLASS"
        type="button"
        intent="destructive"
        size="sm"
        icon="i-lucide-trash-2"
        :disabled="used(draft)"
        :label="text('DELETE')"
        @click="removeDialog.open()"
      />
    </div>
    <Dialog
      ref="removeDialog"
      type="alert"
      :title="text('DELETE')"
      :description="t('PANEL_BLOCKS.CALCULATION_CARD_DELETE_CONFIRM')"
      :confirm-button-label="text('DELETE')"
      @confirm="remove"
    />
  </form>
</template>
