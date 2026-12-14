<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { formatPanelDate } from '../panelConstants';

const props = defineProps({
  result: { type: Object, required: true },
  attributeLabels: { type: Object, default: () => ({}) },
});
const { t, te, locale } = useI18n();
const context = computed(() => props.result.context);
const changed = computed(
  () =>
    context.value &&
    (context.value.overrides?.filters?.length || context.value.overrides?.range)
);
const labelFor = filter => {
  const custom =
    filter.custom_attribute_type === 'contact_attribute'
      ? 'contact_ca:'
      : 'ca:';
  const key = `REPORT_PANELS.SCOPE.FILTER_NAMES.${filter.attribute_key}`;
  return (
    props.attributeLabels[custom + filter.attribute_key] ||
    (te(key) ? t(key) : filter.attribute_key)
  );
};
const valuesFor = (filter, saved = false) => {
  const entity = ['contact', 'contact_attribute'].includes(
    filter.custom_attribute_type
  )
    ? 'contact'
    : 'conversation';
  const values = saved
    ? context.value.saved_display_values
    : context.value.display_values;
  return values?.[`${entity}:${filter.attribute_key}`] || filter.values;
};
const operatorFor = filter => {
  const key = `REPORT_PANELS.SCOPE.OPERATORS.${filter.filter_operator}`;
  return te(key) ? t(key) : t('REPORT_PANELS.SCOPE.FILTERED');
};
const range = computed(() => {
  const options = {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: context.value.timezone,
  };
  return [context.value.since, context.value.until]
    .map(value =>
      formatPanelDate(new Date(value * 1000), locale.value, options)
    )
    .join(' · ');
});
</script>

<template>
  <div
    v-if="context"
    class="grid gap-1 text-xs text-n-slate-11 min-w-0"
    data-testid="card-context"
  >
    <p>
      {{
        [
          t(`REPORT_PANELS.V2.SCOPE_${context.filter_scope.toUpperCase()}`),
          t(`REPORT_PANELS.V2.DATE_${context.date_basis.toUpperCase()}`),
        ].join(' · ')
      }}
    </p>
    <p>{{ range }} · {{ context.timezone }}</p>
    <p v-if="result.unit === 'seconds'">
      {{
        t(
          context.business_hours
            ? 'REPORT_PANELS.V2.BUSINESS'
            : 'REPORT_PANELS.V2.NATURAL'
        )
      }}
    </p>
    <p v-if="result.samples != null">
      {{ t('REPORT_PANELS.V2.SAMPLES', { count: result.samples }) }}
    </p>
    <p v-if="changed" class="font-medium text-n-slate-12">
      {{ t('REPORT_PANELS.V2.TEMPORARY_APPLIED') }}
    </p>
    <p
      v-if="
        context.date_basis === 'conversation_created' &&
        [
          'avg_first_response_time',
          'avg_resolution_time',
          'reply_time',
          'incoming_messages_count',
          'outgoing_messages_count',
          'resolutions_count',
        ].includes(result.metric)
      "
    >
      {{ t('REPORT_PANELS.V2.COHORT') }}
    </p>
    <details class="mt-1">
      <summary
        class="cursor-pointer rounded-sm focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      >
        {{ t('REPORT_PANELS.SCOPE.DETAILS') }}
      </summary>
      <div class="grid gap-2 pt-2 break-words">
        <p>{{ t('REPORT_PANELS.V2.CURRENT_FILTERS') }}</p>
        <p v-for="(filter, index) in context.filters" :key="index">
          {{ labelFor(filter) }} · {{ operatorFor(filter) }} ·
          {{ valuesFor(filter).join(', ') }}
        </p>
        <p v-if="!context.filters.length">
          {{ t('REPORT_PANELS.SCOPE.NO_FILTERS') }}
        </p>
        <template v-if="changed">
          <p>{{ t('REPORT_PANELS.V2.SAVED_FILTERS') }}</p>
          <p
            v-for="(filter, index) in context.saved_filters"
            :key="`saved-${index}`"
          >
            {{ labelFor(filter) }} · {{ operatorFor(filter) }} ·
            {{ valuesFor(filter, true).join(', ') }}
          </p>
        </template>
        <p>{{ context.date_attribute }} · {{ context.calculated_at }}</p>
        <p v-if="result.totals_scope === 'shown_rows'">
          {{ t('REPORT_PANELS.V2.SHOWN_TOTALS') }}
        </p>
        <p v-if="result.omitted_categories">
          {{
            t('REPORT_PANELS.V2.OMITTED', { count: result.omitted_categories })
          }}
        </p>
        <p v-if="result.excluded_dates">
          {{
            t('REPORT_PANELS.V2.EXCLUDED_DATES', {
              count: result.excluded_dates,
            })
          }}
        </p>
      </div>
    </details>
  </div>
</template>
