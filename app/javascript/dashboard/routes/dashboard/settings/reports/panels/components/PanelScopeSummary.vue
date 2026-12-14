<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useLocale } from 'shared/composables/useLocale';
import { panelRangeToDates } from '../panelConstants';

const props = defineProps({
  panel: { type: Object, required: true },
  result: { type: Object, default: null },
  attributeLabels: { type: Object, default: () => ({}) },
});
const { t, te } = useI18n();
const { resolvedLocale } = useLocale();
const timezone = computed(() => props.panel.reporting_timezone);
const filters = computed(() => props.panel.filters || []);
const filtered = computed(() => filters.value.length > 0);
const filterGroups = computed(() => [
  filters.value.filter(
    filter =>
      !['contact', 'contact_attribute'].includes(filter.custom_attribute_type)
  ),
  filters.value.filter(filter =>
    ['contact', 'contact_attribute'].includes(filter.custom_attribute_type)
  ),
]);
const population = computed(() =>
  (props.panel.widgets || []).some(
    widget => widget.scope_type && widget.scope_type !== 'account'
  )
    ? t('REPORT_PANELS.SCOPE.PER_INDICATOR')
    : t('REPORT_PANELS.SCOPE.ACCOUNT')
);
const period = computed(() => {
  const dates =
    props.result?.since && props.result?.until
      ? [
          new Date(props.result.since * 1000),
          new Date(props.result.until * 1000),
        ]
      : panelRangeToDates(props.panel);
  const formatter = new Intl.DateTimeFormat(resolvedLocale.value, {
    timeZone: timezone.value,
    day: 'numeric',
    month: 'short',
    year: 'numeric',
  });
  return dates.map(date => formatter.format(date)).join(' – ');
});
const dateField = computed(() => {
  const key = props.panel.date_attribute;
  return !key || key === 'created_at'
    ? t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE_CREATED_AT')
    : props.attributeLabels[key] || key;
});
const status = computed(() => {
  if (!filtered.value) return t('REPORT_PANELS.SCOPE.ALL_STATUSES');
  // OR conditions can broaden a status condition; do not claim an intersection.
  return t('REPORT_PANELS.SCOPE.FILTERED');
});
const labelFor = filter => {
  const key = filter.attribute_key;
  const prefix =
    filter.custom_attribute_type === 'contact_attribute'
      ? 'contact_ca:'
      : 'ca:';
  const label = props.attributeLabels[`${prefix}${key}`];
  const translation = `REPORT_PANELS.SCOPE.FILTER_NAMES.${key}`;
  return label || (te(translation) ? t(translation) : key);
};
const filterText = filter => {
  const operator = `REPORT_PANELS.SCOPE.OPERATORS.${filter.filter_operator}`;
  const values = []
    .concat(filter.values || [])
    .map(value => {
      const key = `REPORT_PANELS.SCOPE.STATUSES.${value}`;
      return filter.attribute_key === 'status' && te(key) ? t(key) : value;
    })
    .join(', ');
  return `${labelFor(filter)} ${te(operator) ? t(operator) : filter.filter_operator} ${values}`;
};
</script>

<template>
  <section
    class="text-sm text-n-slate-11 grid gap-2 my-4 min-w-0"
    :aria-label="t('REPORT_PANELS.SCOPE.TITLE')"
    data-testid="panel-scope"
  >
    <p class="text-n-slate-12 break-words">
      {{ [population, status, timezone].join(' · ') }}
    </p>
    <p>{{ period }}</p>
    <details>
      <summary class="cursor-pointer w-fit">
        {{ t('REPORT_PANELS.SCOPE.DETAILS') }}
      </summary>
      <div class="grid gap-2 mt-2">
        <p>{{ t('REPORT_PANELS.SCOPE.DATE', { field: dateField }) }}</p>
        <p>
          {{
            t(
              panel.business_hours
                ? 'REPORT_PANELS.SCOPE.BUSINESS'
                : 'REPORT_PANELS.SCOPE.CALENDAR'
            )
          }}
        </p>
        <p>{{ t('REPORT_PANELS.SCOPE.METRIC_DATES') }}</p>
        <p v-if="!filtered">{{ t('REPORT_PANELS.SCOPE.NO_FILTERS') }}</p>
        <template v-else>
          <p v-if="filterGroups.every(group => group.length)">
            {{ t('REPORT_PANELS.FILTERS.MIXED_GROUPS_BANNER') }}
          </p>
          <ol
            v-for="(group, groupIndex) in filterGroups"
            :key="groupIndex"
            class="grid gap-1 list-none m-0 p-0"
          >
            <li v-for="(filter, index) in group" :key="index">
              {{ filterText(filter) }}
              <span v-if="index < group.length - 1">{{
                filter.query_operator === 'or'
                  ? t('REPORT_PANELS.SCOPE.OR')
                  : t('REPORT_PANELS.SCOPE.AND')
              }}</span>
            </li>
          </ol>
        </template>
      </div>
    </details>
  </section>
</template>
