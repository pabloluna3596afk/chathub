import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { compareValues } from './compareValues';

export const useReportSorting = sorting => {
  const { locale } = useI18n();
  const collator = computed(
    () =>
      new Intl.Collator(locale.value, {
        sensitivity: 'base',
        numeric: true,
      })
  );
  return (left, right, columnId) => {
    const descending = Boolean(
      sorting().find(item => item.id === columnId)?.desc
    );
    const comparison = compareValues(
      left.getValue(columnId),
      right.getValue(columnId),
      collator.value,
      descending
    );
    // TanStack applies its own direction after the comparator, including to blanks.
    return descending ? -comparison : comparison;
  };
};
