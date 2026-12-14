<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import PanelConditions from './PanelConditions.vue';
import { panelDateBasis } from '../panelDefinition';
import { DATE_PRESETS, panelPickerRangeToUnix } from '../panelConstants';
import { parseISO, format } from 'date-fns';
import { utcToZonedTime } from 'date-fns-tz';

const props = defineProps({
  widget: { type: Object, required: true },
  panel: { type: Object, required: true },
  filterTypes: { type: Array, required: true },
  capabilities: { type: Object, default: null },
  timezone: { type: String, required: true },
});
const emit = defineEmits(['update']);
const { t } = useI18n();
const update = changes => emit('update', changes);
const scopeOptions = computed(() =>
  ['panel', 'custom'].map(value => ({
    value,
    label: t(`REPORT_PANELS.V2.SCOPE_${value.toUpperCase()}`),
  }))
);
const dates = computed(() => {
  const defaultBasis = panelDateBasis(props.widget);
  const options =
    props.capabilities?.metrics?.[props.widget.metric]?.date_bases;
  const bases =
    props.widget.source === 'aggregation'
      ? [defaultBasis]
      : [...(options || [defaultBasis])];
  if (
    props.widget.source === 'aggregation' ||
    props.capabilities?.metrics?.[props.widget.metric]?.custom_date_axis ||
    props.widget.type === 'table'
  )
    bases.push('attribute');
  return bases.map(value => ({
    value,
    label: t(`REPORT_PANELS.V2.DATE_${value.toUpperCase()}`),
  }));
});
const axes = computed(() =>
  (props.capabilities?.attributes || [])
    .filter(
      attribute =>
        attribute.date_axis &&
        attribute.entity ===
          (props.widget.aggregation_entity === 'contacts'
            ? 'contact'
            : 'conversation')
    )
    .map(attribute => ({ value: `ca:${attribute.key}`, label: attribute.key }))
);
const presets = computed(() =>
  DATE_PRESETS.map(item => ({ value: item.value, label: t(item.labelKey) }))
);
const copy = () =>
  update({
    filters: JSON.parse(JSON.stringify(props.panel.filters)),
    date_preset: props.panel.date_preset,
    custom_since: props.panel.custom_since,
    custom_until: props.panel.custom_until,
  });
const dateValue = key => {
  const value = props.widget[key];
  return value
    ? format(
        utcToZonedTime(new Date(value * 1000), props.timezone),
        'yyyy-MM-dd'
      )
    : '';
};
const changeDate = (key, value) => {
  const calendarDays = [parseISO(value), parseISO(value)];
  const range = panelPickerRangeToUnix(calendarDays, props.timezone);
  update({ [key]: range[key === 'custom_since' ? 0 : 1] });
};
</script>

<template>
  <div
    class="grid gap-3 border-t border-n-weak pt-3"
    data-testid="widget-scope"
  >
    <label class="grid gap-1.5 text-sm text-n-slate-12">
      <span>{{ t('REPORT_PANELS.V2.SCOPE') }}</span>
      <ComboBox
        :model-value="widget.filter_scope"
        :options="scopeOptions"
        :allow-deselect="false"
        :aria-label="t('REPORT_PANELS.V2.SCOPE')"
        @update:model-value="value => update({ filter_scope: value })"
      />
    </label>
    <template v-if="widget.filter_scope === 'custom'">
      <Button
        :label="t('REPORT_PANELS.V2.COPY')"
        icon="i-lucide-copy"
        intent="tertiary"
        size="sm"
        @click="copy"
      />
      <ComboBox
        :model-value="widget.date_preset"
        :options="presets"
        :allow-deselect="false"
        :aria-label="t('REPORT_PANELS.FIELDS.DATE_PRESET')"
        @update:model-value="
          value =>
            update({
              date_preset: value,
              custom_since: null,
              custom_until: null,
            })
        "
      />
      <div
        v-if="widget.date_preset === 'custom'"
        class="grid gap-2 sm:grid-cols-2"
      >
        <Input
          :model-value="dateValue('custom_since')"
          type="date"
          :label="t('REPORT_PANELS.EDITOR.START_DATE')"
          @update:model-value="value => changeDate('custom_since', value)"
        />
        <Input
          :model-value="dateValue('custom_until')"
          type="date"
          :label="t('REPORT_PANELS.EDITOR.END_DATE')"
          @update:model-value="value => changeDate('custom_until', value)"
        />
      </div>
      <PanelConditions
        :model-value="widget.filters || []"
        :types="filterTypes"
        :timezone="timezone"
        @update:model-value="filters => update({ filters })"
      />
    </template>
    <label class="grid gap-1.5 text-sm text-n-slate-12">
      <span>{{ t('REPORT_PANELS.V2.DATE') }}</span>
      <ComboBox
        :model-value="widget.date_basis"
        :options="dates"
        :allow-deselect="false"
        :aria-label="t('REPORT_PANELS.V2.DATE')"
        @update:model-value="value => update({ date_basis: value })"
      />
    </label>
    <ComboBox
      v-if="widget.date_basis === 'attribute'"
      :model-value="widget.date_attribute"
      :options="axes"
      :aria-label="t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE')"
      @update:model-value="
        value =>
          update({
            date_attribute: value,
            aggregation_group_field:
              widget.source === 'aggregation' ? value : '',
          })
      "
    />
  </div>
</template>
