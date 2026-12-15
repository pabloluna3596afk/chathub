<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import BlockChoices from './BlockChoices.vue';
import { calculationType, MAX_CALCULATIONS } from '../panelCalculations';

const props = defineProps({
  catalog: { type: Object, required: true },
  definitions: { type: Array, required: true },
});
const emit = defineEmits(['update:definitions']);
const { t } = useI18n();
const draft = ref(null);
const pendingDelete = ref(null);
const removeDialog = ref(null);
const validation = ref('');
const text = key => t(`PANEL_CALCULATIONS.${key}`);
const create = scope => {
  validation.value = '';
  draft.value = {
    id: crypto.randomUUID(),
    name: '',
    scope,
    expression: { operator: 'subtract', left: {}, right: {} },
  };
};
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
    draft.value = null;
  } catch (error) {
    validation.value = error.message;
  }
};
const remove = () => {
  emit(
    'update:definitions',
    props.definitions.filter(item => item.id !== pendingDelete.value.id)
  );
  removeDialog.value.close();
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
  <section class="grid min-w-0 gap-2 border-t border-n-weak pt-3">
    <h3 class="m-0 text-sm font-medium">{{ text('TITLE') }}</h3>
    <p class="m-0 text-xs text-n-slate-11">{{ text('SAVED_HINT') }}</p>
    <div
      v-for="item in definitions"
      :key="item.id"
      class="flex min-w-0 items-center gap-1"
    >
      <span class="min-w-0 flex-1 break-words text-sm">{{ item.name }}</span>
      <Button
        intent="tertiary"
        size="xs"
        icon="i-lucide-pencil"
        :aria-label="text('EDIT') + ': ' + item.name"
        @click="
          draft = JSON.parse(JSON.stringify(item));
          validation = '';
        "
      />
      <Button
        intent="destructive"
        size="xs"
        icon="i-lucide-trash-2"
        :disabled="used(item)"
        :aria-label="text('DELETE') + ': ' + item.name"
        @click="
          pendingDelete = item;
          removeDialog.open();
        "
      />
    </div>
    <template v-if="!draft">
      <Button
        intent="secondary"
        :disabled="definitions.length >= MAX_CALCULATIONS"
        :label="text('CREATE_RECORD')"
        @click="create('record')"
      />
      <Button
        intent="secondary"
        :disabled="definitions.length >= MAX_CALCULATIONS"
        :label="text('CREATE_METRIC')"
        @click="create('metric')"
      />
    </template>
    <form
      v-else
      class="grid gap-3 rounded-lg border border-n-weak bg-n-alpha-1 p-3"
      @submit.prevent="save"
    >
      <h4 class="m-0 text-sm font-medium">
        {{ text(draft.scope === 'record' ? 'RECORD' : 'METRIC') }}
      </h4>
      <Input v-model="draft.name" :label="text('NAME')" maxlength="120" />
      <template v-for="side in ['left', 'right']" :key="side">
        <span class="text-xs font-medium">{{
          text(side === 'left' ? 'LEFT' : 'RIGHT')
        }}</span>
        <div class="max-h-44 overflow-y-auto">
          <BlockChoices
            :options="operands"
            :model-value="operandKey(draft.expression[side])"
            @update:model-value="chooseOperand(side, $event)"
          />
        </div>
        <Input
          v-if="Object.hasOwn(draft.expression[side], 'value')"
          type="number"
          :label="text('CONSTANT')"
          :model-value="draft.expression[side].value"
          @update:model-value="draft.expression[side].value = Number($event)"
        />
        <template v-if="side === 'left'">
          <span class="text-xs font-medium">{{ text('OPERATOR') }}</span>
          <BlockChoices
            :options="
              (catalog.operators || []).map(value => ({
                value,
                label: text(`OPERATORS.${value}`),
              }))
            "
            :model-value="draft.expression.operator"
            grid
            @update:model-value="draft.expression.operator = $event"
          />
        </template>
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
      <div class="flex flex-wrap gap-2">
        <Button intent="primary" :label="text('SAVE')" type="submit" />
        <Button
          intent="secondary"
          :label="text('CANCEL')"
          @click="draft = null"
        />
      </div>
    </form>
    <Dialog
      ref="removeDialog"
      type="alert"
      :title="text('DELETE')"
      :description="text('DELETE_CONFIRM')"
      :confirm-button-label="text('DELETE')"
      @confirm="remove"
    />
  </section>
</template>
