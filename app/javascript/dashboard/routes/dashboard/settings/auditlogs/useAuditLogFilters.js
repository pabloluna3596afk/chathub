import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { endOfDay, startOfDay } from 'date-fns';
import { useLocale } from 'shared/composables/useLocale';
import {
  DATE_RANGE_TYPES,
  dateRanges,
  getActiveDateRange,
} from 'dashboard/components/ui/DatePicker/helpers/DatePickerHelper';
import { EVENT_TYPE_GROUPS } from 'dashboard/helper/auditlogHelper';

const NEWEST_FIRST = 'desc';
const toDate = seconds => new Date(seconds * 1000);
const toUnixTime = date => Math.floor(date.getTime() / 1000);

/** Query of a date window that covers whole days. */
export const dateWindowQuery = (start, end, range) => ({
  range,
  since: toUnixTime(startOfDay(start)),
  until: toUnixTime(endOfDay(end)),
});

/** Query that a new value of one of the filters produces. */
export const auditFilterQuery = (key, value) => {
  if (key === 'type') return { type: value.join(',') || undefined };
  if (key === 'sort') {
    return { sort: value === NEWEST_FIRST ? undefined : value };
  }
  if (!value) return { range: undefined, since: undefined, until: undefined };
  const { start, end } = getActiveDateRange(value, new Date());
  return dateWindowQuery(start, end, value);
};

/**
 * Filters of the audit log for `ListToolbar`. Their values live in the URL.
 *
 * @param {import('vue').Ref<Object>} filters - `auditLogFiltersFromQuery` result.
 * @param {import('vue').Ref<string>} range - Name of the date range in the URL.
 */
export function useAuditLogFilters(filters, range) {
  const { t } = useI18n();
  const { resolvedLocale } = useLocale();

  const windowLabel = computed(() => {
    const format = new Intl.DateTimeFormat(resolvedLocale.value, {
      day: 'numeric',
      month: 'short',
    });
    const { since, until } = filters.value;
    return `${format.format(toDate(since))} – ${format.format(toDate(until))}`;
  });

  const rangeValue = computed(() => {
    if (!filters.value.since) return '';
    return dateRanges.some(({ value }) => value === range.value)
      ? range.value
      : DATE_RANGE_TYPES.CUSTOM_RANGE;
  });

  const rangeOptions = computed(() => [
    { value: '', label: t('AUDIT_LOGS.FILTERS.ANY_DATE') },
    ...dateRanges.map(({ value, label }) => ({
      value,
      label:
        value === DATE_RANGE_TYPES.CUSTOM_RANGE && rangeValue.value === value
          ? windowLabel.value
          : t(label),
    })),
  ]);

  return computed(() => [
    {
      key: 'range',
      label: t('AUDIT_LOGS.FILTERS.DATE'),
      icon: 'i-lucide-calendar-range',
      value: rangeValue.value,
      defaultValue: '',
      options: rangeOptions.value,
    },
    {
      key: 'type',
      label: t('AUDIT_LOGS.FILTERS.EVENT'),
      icon: 'i-lucide-list-filter',
      multiple: true,
      value: filters.value.types || [],
      options: EVENT_TYPE_GROUPS.flatMap(group =>
        group.types.map(({ value, key }) => ({
          value,
          label: t(`AUDIT_LOGS.FILTERS.EVENT_TYPES.${key}`),
          section: t(`AUDIT_LOGS.FILTERS.EVENT_TYPE_GROUPS.${group.key}`),
        }))
      ),
    },
    {
      key: 'sort',
      label: t('AUDIT_LOGS.FILTERS.ORDER'),
      icon: 'i-lucide-arrow-down-up',
      persistent: true,
      value: filters.value.sort || NEWEST_FIRST,
      defaultValue: NEWEST_FIRST,
      options: [
        { value: NEWEST_FIRST, label: t('AUDIT_LOGS.FILTERS.SORT.NEWEST') },
        { value: 'asc', label: t('AUDIT_LOGS.FILTERS.SORT.OLDEST') },
      ],
    },
  ]);
}
