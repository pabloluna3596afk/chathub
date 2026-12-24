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
import CardLayout from 'dashboard/components-next/CardLayout.vue';
import InfoChip from 'dashboard/components-next/ListCard/InfoChip.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import PanelRowActions from './components/PanelRowActions.vue';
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

const requestDeletion = panel => {
  if (!isAdmin.value || panel.can_edit === false) return;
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

    <template v-else>
      <div class="flex flex-col gap-3 md:hidden">
        <CardLayout
          v-for="panel in sortedPanels"
          :key="panel.id"
          padding="compact"
          class="min-w-0"
          data-testid="panel-card"
        >
          <div class="min-w-0">
            <div class="flex min-w-0 items-center gap-2">
              <button
                type="button"
                class="min-h-8 min-w-0 flex-1 truncate px-0 text-start text-heading-3 text-n-slate-12"
                @click="openPanel(panel.id)"
              >
                {{ panel.name }}
              </button>
              <InfoChip v-if="panel.favorite" tone="warning">
                {{ t('REPORT_PANELS.FAVORITE') }}
              </InfoChip>
              <PanelRowActions
                class="shrink-0"
                :panel="panel"
                :can-edit="isAdmin && panel.can_edit !== false"
                @open="openPanel(panel.id)"
                @edit="editPanel(panel.id)"
                @favorite="toggleFavorite(panel)"
                @delete="requestDeletion(panel)"
              />
            </div>
            <p
              v-if="panel.description"
              class="m-0 truncate text-sm text-n-slate-11"
            >
              {{ panel.description }}
            </p>
            <div class="mt-1.5 flex min-w-0 flex-wrap gap-1.5">
              <InfoChip>{{ periodLabel(panel) }}</InfoChip>
              <InfoChip>
                {{ t('PANEL_BLOCKS.CARDS') }}
                {{ numberFormatter.format(widgetCount(panel)) }}
              </InfoChip>
              <InfoChip>
                {{ t('REPORT_PANELS.LIST.COLUMNS.FILTERS') }}
                {{ numberFormatter.format(filterCount(panel)) }}
              </InfoChip>
              <InfoChip>
                {{ t('REPORT_PANELS.LIST.COLUMNS.UPDATED') }}
                {{ updatedLabel(panel) }}
              </InfoChip>
            </div>
          </div>
        </CardLayout>
      </div>
      <div
        class="hidden md:block rounded-xl border border-n-weak bg-n-solid-2 overflow-x-auto min-w-0 max-w-full"
      >
        <table class="w-full min-w-[40rem] table-fixed divide-y divide-n-weak">
          <thead class="border-t border-n-weak">
            <tr>
              <th
                scope="col"
                class="py-2 px-3 text-start text-xs font-medium text-n-slate-11 w-[32%] sticky start-0 z-20 bg-n-solid-2"
              >
                <span class="block truncate">
                  {{ t('REPORT_PANELS.LIST.COLUMNS.NAME') }}
                </span>
              </th>
              <th
                scope="col"
                class="py-2 px-3 text-start text-xs font-medium text-n-slate-11 w-[18%]"
              >
                <span class="block truncate">
                  {{ t('REPORT_PANELS.LIST.COLUMNS.PERIOD') }}
                </span>
              </th>
              <th
                scope="col"
                class="py-2 px-3 text-end text-xs font-medium text-n-slate-11 w-[10%]"
              >
                <span class="block truncate">
                  {{ t('PANEL_BLOCKS.CARDS') }}
                </span>
              </th>
              <th
                scope="col"
                class="py-2 px-3 text-end text-xs font-medium text-n-slate-11 w-[10%]"
              >
                <span class="block truncate">
                  {{ t('REPORT_PANELS.LIST.COLUMNS.FILTERS') }}
                </span>
              </th>
              <th
                scope="col"
                class="py-2 px-3 text-start text-xs font-medium text-n-slate-11 w-[14%]"
              >
                <span class="block truncate">
                  {{ t('REPORT_PANELS.LIST.COLUMNS.UPDATED') }}
                </span>
              </th>
              <th
                scope="col"
                class="py-2 px-3 text-end text-xs font-medium text-n-slate-11 w-[16%]"
              >
                <span class="block truncate">
                  {{ t('REPORT_PANELS.LIST.COLUMNS.ACTIONS') }}
                </span>
              </th>
            </tr>
          </thead>
          <tbody class="divide-y divide-n-weak">
            <tr
              v-for="panel in sortedPanels"
              :key="panel.id"
              class="group cursor-pointer hover:bg-n-slate-2 dark:hover:bg-n-solid-3"
              @click="openPanel(panel.id)"
            >
              <td
                class="py-1.5 px-3 min-w-0 sticky start-0 z-10 bg-n-solid-2 group-hover:bg-n-slate-2 dark:group-hover:bg-n-solid-3"
              >
                <div class="flex flex-col min-w-0 leading-tight">
                  <div class="flex items-center gap-2 min-w-0">
                    <span
                      class="text-sm text-n-slate-12 truncate font-medium"
                      :title="panel.name"
                    >
                      {{ panel.name }}
                    </span>
                    <span
                      v-if="panel.favorite"
                      class="shrink-0 text-xs text-n-amber-11"
                    >
                      {{ t('REPORT_PANELS.FAVORITE') }}
                    </span>
                  </div>
                  <span
                    v-if="panel.description"
                    class="text-xs text-n-slate-11 truncate"
                    :title="panel.description"
                  >
                    {{ panel.description }}
                  </span>
                </div>
              </td>
              <td class="py-1.5 px-3 text-sm text-n-slate-12">
                <span class="line-clamp-2">{{ periodLabel(panel) }}</span>
              </td>
              <td
                class="py-1.5 px-3 text-sm text-n-slate-12 text-end whitespace-nowrap"
              >
                {{ numberFormatter.format(widgetCount(panel)) }}
              </td>
              <td
                class="py-1.5 px-3 text-sm text-n-slate-12 text-end whitespace-nowrap"
              >
                {{ numberFormatter.format(filterCount(panel)) }}
              </td>
              <td class="py-1.5 px-3 text-sm text-n-slate-11">
                <span class="block truncate">{{ updatedLabel(panel) }}</span>
              </td>
              <td class="py-1.5 px-3">
                <div class="flex items-center justify-end gap-1">
                  <PanelRowActions
                    :panel="panel"
                    :can-edit="isAdmin && panel.can_edit !== false"
                    @open="openPanel(panel.id)"
                    @edit="editPanel(panel.id)"
                    @favorite="toggleFavorite(panel)"
                    @delete="requestDeletion(panel)"
                  />
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </template>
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
