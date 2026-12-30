import { computed, unref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useListFilters } from 'dashboard/composables/useListFilters';
import { includesText } from 'shared/helpers/textSearch';
import { compareValues } from './compareValues';

export const initialTableState = () => ({
  query: '',
  filters: {},
  sort: '',
  order: '',
  page: 1,
  perPage: 25,
});

export function useListTable({
  rows,
  columns,
  state,
  serverSide,
  remoteSort,
  search,
  total,
}) {
  const { locale } = useI18n();
  const change = patch => {
    state.value = { ...state.value, ...patch };
  };
  const searchQuery = computed({
    get: () => state.value.query,
    set: query => change({ query, page: 1 }),
  });
  const columnFilters = computed(() =>
    unref(columns)
      .filter(column => column.filter)
      .map(column => ({
        ...column.filter,
        key: column.key,
        label: column.label,
        multiple: true,
        model: computed({
          get: () => state.value.filters[column.key] || [],
          set: value =>
            change({
              filters: { ...state.value.filters, [column.key]: value },
              page: 1,
            }),
        }),
        matches:
          column.filter.matches ||
          ((row, value) =>
            (column.filter.value
              ? column.filter.value(row)
              : row[column.key]) === value),
      }))
  );
  const filterState = useListFilters({
    records: rows,
    searchQuery,
    search: (records, query) => {
      if (unref(serverSide)) return records;
      if (unref(search)) return unref(search)(records, query);
      return records.filter(row =>
        unref(columns).some(column =>
          includesText(
            column.value ? column.value(row) : row[column.key],
            query
          )
        )
      );
    },
    filters: columnFilters,
  });
  const filteredRows = computed(() =>
    unref(serverSide) ? unref(rows) : filterState.filteredRecords.value
  );
  const sortedRows = computed(() => {
    if (unref(serverSide) || unref(remoteSort) || !state.value.sort)
      return filteredRows.value;
    const column = unref(columns).find(
      item => item.sortKey === state.value.sort
    );
    if (!column) return filteredRows.value;
    const valueOf =
      column.sortValue || column.value || (row => row[column.key]);
    const collator = new Intl.Collator(locale.value, {
      sensitivity: 'base',
      numeric: true,
    });
    return [...filteredRows.value].sort((a, b) =>
      compareValues(valueOf(a), valueOf(b), collator, state.value.order === '-')
    );
  });
  const totalItems = computed(() =>
    unref(serverSide) ? unref(total) : filteredRows.value.length
  );
  const pageRows = computed(() => {
    if (unref(serverSide)) return sortedRows.value;
    const start = (state.value.page - 1) * state.value.perPage;
    return sortedRows.value.slice(start, start + state.value.perPage);
  });
  watch(totalItems, count => {
    const lastPage = Math.max(1, Math.ceil(count / state.value.perPage));
    if (state.value.page > lastPage) change({ page: lastPage });
  });
  const toolbarFilters = computed(() => {
    const filters = unref(serverSide)
      ? columnFilters.value.map(({ model, matches, ...filter }) => ({
          ...filter,
          value: model.value,
        }))
      : filterState.toolbarFilters.value;
    return filters.filter(filter => {
      if (filter.value.length) return true;
      if (unref(serverSide)) return filter.options.length >= 2;
      const definition = columnFilters.value.find(
        item => item.key === filter.key
      );
      return (
        filter.options.filter(option =>
          unref(rows).some(row => definition.matches(row, option.value))
        ).length >= 2
      );
    });
  });
  return {
    ...filterState,
    clearFilters: () => change({ query: '', filters: {}, page: 1 }),
    toolbarFilters,
    searchQuery,
    sortedRows,
    pageRows,
    totalItems,
    change,
    sort: ({ sort, order }) => change({ sort, order, page: 1 }),
    setPage: page => change({ page }),
    setPerPage: perPage => change({ perPage, page: 1 }),
  };
}
