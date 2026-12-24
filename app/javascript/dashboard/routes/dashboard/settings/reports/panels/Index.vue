<script setup>
import { computed, onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useLocale } from 'shared/composables/useLocale';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import PanelHeader from './components/PanelHeader.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import fromUnixTime from 'date-fns/fromUnixTime';

const { t } = useI18n();
const { resolvedLocale: locale } = useLocale();
const numberFormatter = computed(
  () => new Intl.NumberFormat(locale.value, { useGrouping: true })
);
const router = useRouter();
const { accountScopedRoute } = useAccount();
const { isAdmin } = useAdmin();

const loading = ref(true);
const panels = ref([]);
const loadError = ref(false);
const deleteDialog = ref(null);
const pendingDelete = ref(null);
const deleting = ref(false);

const canEdit = panel => isAdmin.value && panel.can_edit !== false;

const requestDeletion = panel => {
  pendingDelete.value = panel;
  deleteDialog.value.open();
};
const deletePanel = async () => {
  if (!isAdmin.value || !pendingDelete.value || deleting.value) return;
  const id = pendingDelete.value.id;
  deleting.value = true;
  try {
    await SavedReportPanelsAPI.delete(id);
    panels.value = panels.value.filter(panel => panel.id !== id);
    deleteDialog.value.close();
    pendingDelete.value = null;
  } catch {
    useAlert(t('PANEL_WORKSPACE.DELETE_ERROR'));
  } finally {
    deleting.value = false;
  }
};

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
  router.push(accountScopedRoute('report_panels_show', { id }, { edit: 1 }));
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
  if (!panel.updated_at) return '—';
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
  {
    key: 'name',
    label: t('REPORT_PANELS.LIST.COLUMNS.NAME'),
    class: 'w-[22rem] min-w-[14rem] max-w-[26rem]',
  },
  {
    key: 'period',
    label: t('REPORT_PANELS.LIST.COLUMNS.PERIOD'),
    class: 'min-w-[8rem] max-w-[12rem]',
    value: periodLabel,
  },
  {
    key: 'cards',
    label: t('PANEL_BLOCKS.CARDS'),
    class: 'min-w-[6rem]',
    numeric: true,
    value: panel => numberFormatter.value.format(widgetCount(panel)),
  },
  {
    key: 'filters',
    label: t('REPORT_PANELS.LIST.COLUMNS.FILTERS'),
    class: 'min-w-[6rem]',
    numeric: true,
    value: panel => numberFormatter.value.format(filterCount(panel)),
  },
  {
    key: 'updated',
    label: t('REPORT_PANELS.LIST.COLUMNS.UPDATED'),
    class: 'min-w-[8rem]',
    value: updatedLabel,
  },
]);

const cardSummary = panel =>
  [
    periodLabel(panel),
    `${t('PANEL_BLOCKS.CARDS')} ${numberFormatter.value.format(widgetCount(panel))}`,
    updatedLabel(panel),
  ].join(' · ');

const panelActions = panel =>
  canEdit(panel)
    ? [
        {
          action: 'edit',
          label: t('REPORT_PANELS.EDIT'),
          icon: 'i-lucide-pencil',
        },
        {
          action: 'favorite',
          label: t('REPORT_PANELS.FAVORITE'),
          icon: 'i-lucide-star',
          isSelected: panel.favorite,
        },
        {
          action: 'delete',
          label: t('PANEL_WORKSPACE.DELETE_PANEL'),
          icon: 'i-lucide-trash-2',
        },
      ]
    : [];

const handlePanelAction = ({ row: panel, action }) => {
  if (!canEdit(panel)) return;
  if (action === 'edit') editPanel(panel.id);
  if (action === 'favorite') toggleFavorite(panel);
  if (action === 'delete') requestDeletion(panel);
};

onMounted(fetchPanels);
</script>

<template>
  <div class="w-full min-w-0 px-4 pb-12 md:px-6 lg:px-8">
    <PanelHeader
      :header-title="t('REPORT_PANELS.HEADER')"
      :header-description="t('REPORT_PANELS.DESCRIPTION')"
    >
      <Button
        v-if="isAdmin"
        :label="t('PANEL_BLOCKS.NEW_PANEL')"
        icon="i-lucide-plus"
        size="sm"
        @click="createPanel"
      />
    </PanelHeader>

    <div v-if="loading" class="flex justify-center py-16">
      <Spinner />
    </div>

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
    <div
      v-else-if="!sortedPanels.length"
      class="rounded-xl border border-dashed border-n-weak p-10 text-center text-n-slate-11"
    >
      <p class="mb-4">{{ t('REPORT_PANELS.EMPTY') }}</p>
    </div>

    <!-- The page is gray: on desktop the table needs its own surface. -->
    <div
      v-else
      class="flex min-w-0 md:rounded-xl md:border md:border-n-weak md:bg-n-surface-1 md:p-1"
    >
      <CompactTable
        fill
        clickable
        :label="t('REPORT_PANELS.HEADER')"
        :columns="columns"
        :rows="sortedPanels"
        :row-actions="isAdmin ? panelActions : null"
        @row-click="openPanel($event.id)"
        @action="handlePanelAction"
      >
        <template #title-note="{ row: panel }">
          <span v-if="panel.favorite" class="shrink-0 text-xs text-n-amber-11">
            {{ t('REPORT_PANELS.FAVORITE') }}
          </span>
          <span
            v-if="panel.description"
            class="min-w-0 truncate text-xs text-n-slate-11"
          >
            {{ panel.description }}
          </span>
        </template>
        <template #meta="{ row: panel }">{{ cardSummary(panel) }}</template>
        <template #trailing="{ row: panel }">
          <span v-if="panel.favorite" class="text-xs text-n-amber-11">
            {{ t('REPORT_PANELS.FAVORITE') }}
          </span>
        </template>
      </CompactTable>
    </div>
    <Dialog
      ref="deleteDialog"
      type="alert"
      :title="t('PANEL_WORKSPACE.DELETE_PANEL')"
      :description="
        t('PANEL_SIMPLE.DELETE_CONFIRM', { name: pendingDelete?.name || '' })
      "
      :confirm-button-label="t('PANEL_WORKSPACE.DELETE_PANEL')"
      :is-loading="deleting"
      :disable-confirm-button="deleting || !pendingDelete"
      @confirm="deletePanel"
    />
  </div>
</template>
