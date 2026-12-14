<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import ConditionRow from 'dashboard/components-next/filter/ConditionRow.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { useConversationFilterContext } from 'dashboard/components-next/filter/provider';
import { useOperators } from 'dashboard/components-next/filter/operators';
import { buildAttributesFilterTypes } from 'dashboard/components-next/filter/helper/filterHelper';
import { useMapGetter } from 'dashboard/composables/store';
import filterQueryGenerator from 'dashboard/helper/filterQueryGenerator';
import { canonicalPanelFilters } from '../panelDefinition';
import { validateSingleFilter } from 'dashboard/helper/validations';

const props = defineProps({
  modelValue: { type: Array, default: () => [] },
  types: { type: Array, default: null },
  temporary: { type: Boolean, default: false },
  timezone: { type: String, default: 'UTC' },
});
const emit = defineEmits(['update:modelValue']);
const { t } = useI18n();
const { filterTypes } = useConversationFilterContext();
const { getOperatorTypes } = useOperators();
const contactAttributes = useMapGetter('attributes/getContactAttributes');
const types = computed(() => {
  if (props.types) return props.types;
  const contact = buildAttributesFilterTypes(
    contactAttributes.value || [],
    getOperatorTypes,
    'contact'
  ).map(item => ({
    ...item,
    attributeKey: `contact_ca:${item.attributeKey}`,
    value: `contact_ca:${item.attributeKey}`,
    sourceAttributeKey: item.attributeKey,
    customAttributeType: 'contact_attribute',
  }));
  return [...(filterTypes.value || []), ...contact];
});
const lookup = filter => {
  if (filter.custom_attribute_type === 'contact_attribute')
    return `contact_ca:${filter.attribute_key}`;
  if (filter.custom_attribute_type === 'contact')
    return `contact:${filter.attribute_key}`;
  return filter.attribute_key;
};
const hydrate = filters =>
  filters.map(filter => {
    const key = lookup(filter);
    const type = types.value.find(item => item.attributeKey === key);
    const options = filter.values.map(
      id =>
        type?.options?.find(option => option.id === id) || { id, name: `${id}` }
    );
    let values = type ? (filter.values[0] ?? '') : filter.values;
    if (type?.inputType === 'multiSelect') values = options;
    else if (['searchSelect', 'booleanSelect'].includes(type?.inputType))
      [values] = options;
    return {
      attributeKey: key,
      filterOperator: filter.filter_operator,
      values,
      originalKey: filter.attribute_key,
      originalEntity: filter.custom_attribute_type,
    };
  });
const rows = ref(hydrate(props.modelValue));
const serialize = () => {
  if (!rows.value.length) return [];
  const { payload } = filterQueryGenerator(
    rows.value.map(row => {
      const type = types.value.find(
        item => item.attributeKey === row.attributeKey
      );
      return {
        attribute_key: type
          ? type.sourceAttributeKey || row.attributeKey
          : row.originalKey,
        custom_attribute_type: type
          ? type.customAttributeType || ''
          : row.originalEntity,
        filter_operator: row.filterOperator,
        values: row.values,
      };
    })
  );
  return canonicalPanelFilters(payload, types.value, props.timezone);
};
watch(
  rows,
  () => {
    const filters = serialize();
    if (props.temporary && filters.some(validateSingleFilter)) return;
    emit('update:modelValue', filters);
  },
  { deep: true }
);
watch(
  () => props.modelValue,
  value => {
    if (JSON.stringify(value) !== JSON.stringify(serialize()))
      rows.value = hydrate(value);
  },
  { deep: true }
);
const availableTypes = index =>
  types.value.filter(
    type =>
      !type.disabled &&
      !rows.value.some(
        (row, rowIndex) =>
          rowIndex !== index && row.attributeKey === type.attributeKey
      )
  );
const add = () => {
  const type = availableTypes(-1).find(item => item.attributeKey);
  if (!type) return;
  rows.value.push({
    attributeKey: type.attributeKey,
    filterOperator: type.filterOperators[0].value,
    values: '',
  });
};
</script>

<template>
  <div class="grid gap-3 min-w-0" data-testid="panel-conditions">
    <ul class="grid gap-3 min-w-0 [&_button]:max-w-full [&_input]:max-w-full">
      <template v-for="(row, index) in rows" :key="index">
        <ConditionRow
          v-if="types.some(type => type.attributeKey === row.attributeKey)"
          v-model:attribute-key="row.attributeKey"
          v-model:filter-operator="row.filterOperator"
          v-model:values="row.values"
          :filter-types="availableTypes(index)"
          :show-query-operator="false"
          @remove="rows.splice(index, 1)"
        />
        <li v-else class="grid gap-2 text-sm text-n-ruby-11" role="alert">
          {{ t('REPORT_PANELS.V2.CONFIG_ERROR') }}
          <Button
            :label="t('REPORT_PANELS.V2.REMOVE_FILTER')"
            intent="tertiary"
            size="sm"
            @click="rows.splice(index, 1)"
          />
        </li>
      </template>
    </ul>
    <Button
      :label="t('REPORT_PANELS.FILTERS.ADD')"
      icon="i-lucide-filter"
      intent="tertiary"
      size="sm"
      class="justify-self-start"
      :disabled="rows.length >= 10"
      data-testid="add-filter"
      @click="add"
    />
    <p v-if="temporary" class="text-xs text-n-slate-11">
      {{ t('REPORT_PANELS.V2.TEMPORARY_HINT') }}
    </p>
  </div>
</template>
