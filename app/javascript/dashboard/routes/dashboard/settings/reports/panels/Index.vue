<script setup>
import { computed, onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useLocale } from 'shared/composables/useLocale';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import PanelHeader from './components/PanelHeader.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import fromUnixTime from 'date-fns/fromUnixTime';

const FAVORITE_VISIBILITY_CLASS =
  'opacity-0 group-hover/row:opacity-100 group-focus-within/row:opacity-100 focus-within:opacity-100 has-[[aria-expanded=true]]:opacity-100 [&[open]]:opacity-100 [@media(hover:none)]:opacity-100';

const { t } = useI18n();
const { resolvedLocale: locale } = useLocale();
const numberFormatter = computed(
  () => new Intl.NumberFormat(locale.value, { useGrouping: true })
);
const router = useRouter();
const { accountScopedRoute } = useAccount();
const loading = ref(true);
const panels = ref([]);
const loadError = ref(false);
const sortedPanels = computed(() =>
  [...panels.value].sort((a, b) => Number(b.favorite) - Number(a.favorite))
);
const fetchPanels = async () => {
  loading.value = true;
  loadError.value = false;
  try {
    const { data } = await SavedReportPanelsAPI.get();
    panels.value = data;
  } catch {
    loadError.value = true;
    useAlert(t('REPORT_PANELS.ERRORS.LOAD'));
  } finally {
    loading.value = false;
  }
};
const openPanel = id => {
  router.push(accountScopedRoute('report_panels_show', { id }));
};
const editPanel = id => {
  router.push(accountScopedRoute('report_panels_edit', { id }));
};
const createPanel = () => {
  router.push(accountScopedRoute('report_panels_new'));
};
const periodLabel = panel => {
  const key = panel.date_preset?.toUpperCase();
  return key
    ? t(`REPORT_PANELS.DATE_PRESETS.${key}`)
    : t('REPORT_PANELS.DATE_PRESETS.LAST_7_DAYS');
};
const widgetCount = panel =>
  Array.isArray(panel.widgets) ? panel.widgets.length : 0;
const filterCount = panel =>
  Array.isArray(panel.filters) ? panel.filters.length : 0;
const updatedLabel = panel => {
  if (!panel.updated_at) return '';
  return new Intl.DateTimeFormat(locale.value, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
  }).format(fromUnixTime(panel.updated_at));
};
const toggleFavorite = async panel => {
  try {
    const { data } = await SavedReportPanelsAPI.update(panel.id, {
      saved_report_panel: { favorite: !panel.favorite },
      expected_lock_version: panel.lock_version,
    });
    panels.value = panels.value.map(item =>
      item.id === panel.id ? data : item
    );
  } catch {
    useAlert(t('REPORT_PANELS.ERRORS.SAVE'));
  }
};
const columns = computed(() => [
  { key: 'name', sortKey: 'name', label: t('REPORT_PANELS.LIST.COLUMNS.NAME') },
  {
    key: 'period',
    sortKey: 'period',
    label: t('REPORT_PANELS.LIST.COLUMNS.PERIOD'),
    value: periodLabel,
  },
  {
    key: 'widgets',
    sortKey: 'widgets',
    label: t('PANEL_BLOCKS.CARDS'),
    value: widgetCount,
    numeric: true,
  },
  {
    key: 'filters',
    sortKey: 'filters',
    label: t('REPORT_PANELS.LIST.COLUMNS.FILTERS'),
    value: filterCount,
    numeric: true,
  },
  {
    key: 'updated',
    sortKey: 'updated',
    label: t('REPORT_PANELS.LIST.COLUMNS.UPDATED'),
    value: updatedLabel,
    sortValue: panel => panel.updated_at,
  },
  {
    key: 'favorite',
    sortKey: 'favorite',
    sortValue: panel => Number(panel.favorite),
    label: t('REPORT_PANELS.FAVORITE'),
    class: 'w-20',
  },
]);
const rowActions = () => [
  { action: 'edit', label: t('REPORT_PANELS.EDIT'), icon: 'i-lucide-pencil' },
  {
    action: 'open',
    label: t('REPORT_PANELS.OPEN'),
    icon: 'i-lucide-arrow-right',
  },
];
const handleAction = ({ row, action }) => {
  if (action === 'edit') editPanel(row.id);
  if (action === 'open') openPanel(row.id);
};
onMounted(fetchPanels);
</script>

<template>
  <div class="w-full min-w-0">
    <PanelHeader
      :header-title="t('REPORT_PANELS.HEADER')"
      :header-description="t('REPORT_PANELS.DESCRIPTION')"
    >
      <Button
        :label="t('PANEL_BLOCKS.NEW_PANEL')"
        icon="i-lucide-plus"
        size="sm"
        @click="createPanel"
      />
    </PanelHeader>
    <div v-if="loading" class="flex justify-center py-16"><Spinner /></div>
    <div
      v-else-if="loadError"
      role="alert"
      class="grid gap-3 py-8 text-n-ruby-11"
    >
      <p>{{ t('REPORT_PANELS.ERRORS.LOAD') }}</p>
      <Button
        :label="t('REPORT_PANELS.RETRY')"
        size="sm"
        class="justify-self-start"
        data-testid="retry-list"
        @click="fetchPanels"
      />
    </div>
    <ListTable
      v-else
      :count-label="count => t('LIST_TABLE.PANELS_COUNT', count, { n: count })"
      :label="t('REPORT_PANELS.HEADER')"
      :columns="columns"
      :rows="sortedPanels"
      :empty-message="t('REPORT_PANELS.EMPTY')"
      :row-actions="rowActions"
      clickable
      @row-click="panel => openPanel(panel.id)"
      @action="handleAction"
    >
      <template #title-note="{ row }">
        <span class="truncate text-n-slate-11">{{ row.description }}</span>
      </template>
      <template #meta="{ row }">
        <span class="block truncate">{{ row.description }}</span>
        <span class="block truncate">{{ periodLabel(row) }}</span>
        <span class="block truncate">
          {{ t('PANEL_BLOCKS.CARDS') }}
          {{ numberFormatter.format(widgetCount(row)) }}
          <span aria-hidden="true">&middot;</span>
          {{ t('REPORT_PANELS.LIST.COLUMNS.FILTERS') }}
          {{ numberFormatter.format(filterCount(row)) }}
        </span>
        <span class="block truncate">{{ updatedLabel(row) }}</span>
      </template>
      <template #cell-favorite="{ row }">
        <Button
          variant="ghost"
          size="xs"
          icon="i-lucide-star"
          :class="row.favorite ? 'text-n-amber-11' : FAVORITE_VISIBILITY_CLASS"
          :aria-label="t('REPORT_PANELS.FAVORITE')"
          :aria-pressed="row.favorite"
          @click.stop="toggleFavorite(row)"
        />
      </template>
      <template #trailing="{ row }">
        <Button
          variant="ghost"
          size="sm"
          icon="i-lucide-star"
          :class="row.favorite ? 'text-n-amber-11' : FAVORITE_VISIBILITY_CLASS"
          :aria-label="t('REPORT_PANELS.FAVORITE')"
          :aria-pressed="row.favorite"
          @click.stop="toggleFavorite(row)"
        />
      </template>
    </ListTable>
  </div>
</template>
