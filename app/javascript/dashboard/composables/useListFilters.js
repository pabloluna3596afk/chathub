import { computed, unref } from 'vue';
import {
  emptyValue,
  hasValue,
  isNarrowing,
} from 'dashboard/components-next/list-toolbar/filterState';

/**
 * Search and filters of a list that is already loaded in the browser, ready for
 * `ListToolbar`. Values of one filter add up; different filters narrow each other.
 *
 * @param {Object} config
 * @param {import('vue').Ref<Array>} config.records
 * @param {import('vue').Ref<string>} config.searchQuery
 * @param {(records: Array, query: string) => Array} config.search
 * @param {import('vue').Ref<Array>} config.filters - Each one:
 *   `{ key, label, icon, options, model, multiple?, defaultValue?, matches(record, value) }`,
 *   where `model` is the ref with its value (a list when `multiple`).
 */
export function useListFilters({ records, searchQuery, search, filters }) {
  // A choice that no longer exists, like a deleted category, stops filtering.
  const resolved = computed(() =>
    unref(filters).map(filter => ({
      ...filter,
      value: filter.multiple
        ? filter.model.value.filter(value =>
            filter.options.some(option => option.value === value)
          )
        : filter.model.value,
    }))
  );

  const searchedRecords = computed(() => {
    const query = searchQuery.value.trim();
    return query ? search(unref(records), query) : unref(records);
  });

  const passes = (record, filter) =>
    !hasValue(filter) ||
    [filter.value].flat().some(value => filter.matches(record, value));

  const recordsWithout = key => {
    const others = resolved.value.filter(filter => filter.key !== key);
    return searchedRecords.value.filter(record =>
      others.every(filter => passes(record, filter))
    );
  };

  const filteredRecords = computed(() => recordsWithout());

  const toolbarFilters = computed(() =>
    resolved.value.map(({ model, matches, ...filter }) => {
      if (!filter.multiple) return filter;
      const countable = recordsWithout(filter.key);
      return {
        ...filter,
        options: filter.options.map(option => ({
          ...option,
          count: countable.filter(record => matches(record, option.value))
            .length,
        })),
      };
    })
  );

  const hasFilters = computed(() => resolved.value.some(isNarrowing));
  const isFiltered = computed(
    () => hasFilters.value || Boolean(searchQuery.value.trim())
  );

  const setFilter = (key, value) => {
    unref(filters).find(filter => filter.key === key).model.value = value;
  };

  const clearFilters = () => {
    searchQuery.value = '';
    unref(filters).forEach(filter => {
      filter.model.value = emptyValue(filter);
    });
  };

  return {
    filteredRecords,
    toolbarFilters,
    hasFilters,
    isFiltered,
    setFilter,
    clearFilters,
  };
}
