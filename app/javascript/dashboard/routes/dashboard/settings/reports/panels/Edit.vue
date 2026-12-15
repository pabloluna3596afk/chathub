<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useContactOwner } from 'dashboard/composables/useContactOwner';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PanelSelect from './components/PanelSelect.vue';
import CalculationEditor from './components/CalculationEditor.vue';
import BlockInspector from './components/BlockInspector.vue';
import BlockLiveCard from './components/BlockLiveCard.vue';
import BlockFilters from './components/BlockFilters.vue';
import { serializePanelWidget } from './panelDefinition';
import {
  BLOCK_TYPES,
  newBlock,
  missingStep,
  blockTitle,
  blockCalculations,
  calculationKey,
  blockDates,
  blockGroups,
} from './panelBlocks';
import { MAX_CALCULATIONS, calculationCatalog } from './panelCalculations';
const props = defineProps({
  isNew: { type: Boolean, default: false },
  initialReader: { type: Boolean, default: false },
});
const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { currentAccount, accountScopedRoute } = useAccount();
const { contactOwnerEnabled } = useContactOwner();
const inboxes = useMapGetter('inboxes/getInboxes');
const form = ref({
  schema_version: 2,
  timezone: currentAccount.value.reporting_timezone || 'UTC',
  name: t('PANEL_BLOCKS.NEW_PANEL'),
  description: '',
  favorite: false,
  business_hours: false,
  date_preset: 'this_month',
  custom_since: null,
  custom_until: null,
  date_attribute: '',
  filters: [],
  widgets: [],
  calculations: [],
});
watch(
  () => t('PANEL_BLOCKS.NEW_PANEL'),
  (name, previous) => {
    if (props.isNew && form.value.name === previous) form.value.name = name;
  }
);
const baseCatalog = ref({});
const catalog = computed(() =>
  calculationCatalog(baseCatalog.value, form.value.calculations || [])
);
const lockVersion = ref(null);
const selectedId = ref(null);
const openStep = ref(null);
const selectedCalculation = ref(null);
const reader = ref(props.initialReader);
const loading = ref(true);
const loadError = ref(false);
const forbidden = ref(false);
const saving = ref(false);
const saved = ref(false);
const saveError = ref('');
const rename = ref(false);
const removeDialog = ref(null);
const selected = computed(() =>
  form.value.widgets.find(widget => widget.id === selectedId.value)
);
const incomplete = computed(
  () => form.value.widgets.filter(widget => missingStep(widget)).length
);
const types = computed(() =>
  BLOCK_TYPES.map(type => ({
    value: type.kind,
    label: t(`PANEL_BLOCKS.TYPES.${type.kind}`),
    icon: type.icon,
  }))
);
const channels = computed(() => {
  const groups = new Map();
  (inboxes.value || []).forEach(inbox => {
    const value = inbox.channel_type;
    if (!groups.has(value))
      groups.set(value, {
        value,
        label: value.replace('Channel::', ''),
        ids: [],
      });
    groups.get(value).ids.push(inbox.id);
  });
  return [
    { value: 'all', label: t('PANEL_BLOCKS.ALL'), ids: [] },
    ...groups.values(),
  ];
});
const definition = computed(() => ({
  ...form.value,
  widgets: form.value.widgets.map(serializePanelWidget),
}));
const select = widget => {
  selectedId.value = widget.id;
  openStep.value = null;
  selectedCalculation.value = null;
};
const createCalculation = scope => {
  selectedCalculation.value = {
    id: crypto.randomUUID(),
    name: '',
    scope,
    expression: { operator: 'subtract', left: {}, right: {} },
  };
};
const add = kind => {
  const widget = newBlock(kind);
  widget.title = blockTitle(widget, catalog.value, t);
  form.value.widgets.push(widget);
  select(widget);
  saved.value = false;
};
const updateWidget = widget => {
  widget.title = blockTitle(widget, catalog.value, t);
  form.value.widgets.splice(
    form.value.widgets.findIndex(item => item.id === widget.id),
    1,
    widget
  );
  saved.value = false;
};
const updateFilters = values => {
  Object.assign(form.value, values);
  saved.value = false;
};
const updateCalculations = values => {
  form.value.calculations = values;
  const options = blockCalculations(catalog.value, 'calculated', t);
  form.value.widgets.forEach(widget => {
    if (widget.block.data_source !== 'calculated') return;
    if (
      !options.some(option => option.value === calculationKey(widget.block))
    ) {
      widget.block.calculation = null;
      widget.block.operation = null;
    }
    const dates = blockDates(catalog.value, widget.block, t);
    const axis =
      widget.date_basis === 'attribute'
        ? widget.date_attribute
        : widget.date_basis;
    if (!dates.some(date => date.value === axis)) {
      widget.date_basis = dates[0].value;
      widget.date_attribute = '';
    }
    if (
      widget.block.group &&
      !blockGroups(
        catalog.value,
        widget.block,
        contactOwnerEnabled.value
      ).includes(widget.block.group)
    )
      widget.block.group = null;
    widget.title = blockTitle(widget, catalog.value, t);
  });
  saved.value = false;
};
const remove = () => {
  form.value.widgets = form.value.widgets.filter(
    widget => widget.id !== selectedId.value
  );
  selectedId.value = null;
  removeDialog.value.close();
  saved.value = false;
};
const save = async () => {
  saveError.value = '';
  if (!form.value.name.trim() || !form.value.widgets.length) {
    saveError.value = t('PANEL_BLOCKS.SAVE_REQUIRED');
    return;
  }
  saving.value = true;
  try {
    const payload = {
      saved_report_panel: definition.value,
      ...(lockVersion.value === null
        ? {}
        : { expected_lock_version: lockVersion.value }),
    };
    const { data } = props.isNew
      ? await SavedReportPanelsAPI.create(payload)
      : await SavedReportPanelsAPI.update(route.params.id, payload);
    lockVersion.value = data.lock_version;
    saved.value = true;
    if (props.isNew)
      await router.replace(
        accountScopedRoute('report_panels_edit', { id: data.id })
      );
  } catch (error) {
    saveError.value = t(
      error.response?.status === 409
        ? 'REPORT_PANELS.CONFLICT'
        : 'PANEL_BLOCKS.SAVE_ERROR'
    );
  } finally {
    saving.value = false;
  }
};
const load = async () => {
  loading.value = true;
  loadError.value = false;
  try {
    const [capabilities] = await Promise.all([
      SavedReportPanelsAPI.capabilities(),
      store.dispatch('inboxes/get'),
    ]);
    baseCatalog.value = capabilities.data.blocks;
    if (!props.isNew) {
      const { data } = await SavedReportPanelsAPI.show(route.params.id);
      const {
        name,
        description,
        favorite,
        business_hours,
        date_preset,
        custom_since,
        custom_until,
        date_attribute,
        filters,
        widgets,
        calculations = [],
        timezone,
      } = data;
      form.value = {
        schema_version: 2,
        name,
        description,
        favorite,
        business_hours,
        date_preset,
        custom_since,
        custom_until,
        date_attribute,
        filters,
        widgets,
        calculations,
        timezone,
      };
      lockVersion.value = data.lock_version;
      saved.value = true;
      if (widgets.length) select(widgets[0]);
    }
  } catch (error) {
    loadError.value = true;
    forbidden.value = error.response?.status === 403;
  } finally {
    loading.value = false;
  }
};
onMounted(load);
</script>

<template>
  <div
    class="flex w-full min-w-0 flex-col gap-3 py-4"
    data-testid="blocks-editor"
  >
    <header
      class="flex flex-wrap items-center gap-2 border-b border-n-weak pb-3"
    >
      <Button
        intent="tertiary"
        icon="i-lucide-arrow-left"
        :aria-label="t('REPORT_PANELS.BACK')"
        @click="router.push(accountScopedRoute('report_panels_index'))"
      />
      <Input
        v-if="rename"
        v-model="form.name"
        :label="t('REPORT_PANELS.FIELDS.NAME')"
        class="max-w-64"
        @enter="rename = false"
        @blur="rename = false"
        @update:model-value="saved = false"
      />
      <template v-else>
        <h1 class="m-0 min-w-0 max-w-64 truncate text-base font-medium">
          {{ form.name }}
        </h1>
        <Button
          intent="tertiary"
          icon="i-lucide-pencil"
          :aria-label="t('PANEL_BLOCKS.RENAME')"
          @click="rename = true"
        />
      </template>
      <Button intent="secondary" disabled :label="t('PANEL_BLOCKS.SHEET')" />
      <span class="rounded bg-n-alpha-2 px-2 py-1 text-xs text-n-slate-11">{{
        t(saved ? 'PANEL_BLOCKS.SAVED' : 'PANEL_BLOCKS.DRAFT')
      }}</span>
      <div class="flex-1" />
      <Button
        intent="secondary"
        :icon="reader ? 'i-lucide-pencil' : 'i-lucide-eye'"
        :label="
          t(reader ? 'PANEL_BLOCKS.EDIT_MODE' : 'PANEL_BLOCKS.READER_MODE')
        "
        @click="
          reader = !reader;
          selectedCalculation = null;
        "
      />
      <Button
        intent="secondary"
        disabled
        :label="t('PANEL_BLOCKS.SHARE_SOON')"
      />
      <Button
        :label="t('REPORT_PANELS.SAVE')"
        :is-loading="saving"
        :disabled="loading || loadError"
        @click="save"
      />
    </header>
    <p v-if="saveError" class="m-0 text-sm text-n-ruby-11" role="alert">
      {{ saveError }}
    </p>
    <Spinner v-if="loading" />
    <div
      v-else-if="loadError"
      class="grid justify-items-start gap-2 text-sm text-n-ruby-11"
      role="alert"
    >
      {{ t(forbidden ? 'PANEL_BLOCKS.FORBIDDEN' : 'PANEL_BLOCKS.ERROR')
      }}<Button
        intent="secondary"
        :label="t('PANEL_BLOCKS.RETRY')"
        @click="load"
      />
    </div>
    <template v-else>
      <p class="m-0 text-xs text-n-slate-11" role="status">
        {{
          reader
            ? t('PANEL_BLOCKS.READER_HINT')
            : incomplete
              ? t('PANEL_BLOCKS.INCOMPLETE', { count: incomplete })
              : t('PANEL_BLOCKS.COMPLETE')
        }}
      </p>
      <div
        class="grid min-w-0 items-start gap-3"
        :class="
          reader
            ? 'mx-auto w-full max-w-[77.5rem]'
            : 'min-[1200px]:grid-cols-[15rem_minmax(0,1fr)_20rem]'
        "
      >
        <aside
          v-if="!reader"
          class="grid min-w-0 gap-2 rounded-xl border border-n-weak bg-n-solid-1 p-3"
          :aria-label="t('PANEL_BLOCKS.BLOCKS')"
        >
          <h2 class="m-0 text-sm font-medium">
            {{ t('PANEL_BLOCKS.BLOCKS') }}
          </h2>
          <button
            v-for="widget in form.widgets"
            :key="widget.id"
            type="button"
            class="min-w-0 rounded-lg p-2 text-start hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-n-brand"
            :class="{
              'bg-n-alpha-2': !selectedCalculation && selectedId === widget.id,
            }"
            :aria-pressed="!selectedCalculation && selectedId === widget.id"
            @click="select(widget)"
          >
            <span class="flex min-w-0 items-center gap-2">
              <Icon
                :icon="
                  BLOCK_TYPES.find(type => type.kind === widget.block?.kind)
                    ?.icon || 'i-lucide-chart-column'
                "
                class="size-4 shrink-0 text-n-slate-11"
              />
              <span class="min-w-0 flex-1 truncate text-sm">{{
                widget.title
              }}</span>
              <span
                class="size-2 shrink-0 rounded-full"
                :class="missingStep(widget) ? 'bg-n-amber-9' : 'bg-n-teal-9'"
              />
            </span>
            <span
              v-if="missingStep(widget)"
              class="ms-6 mt-1 block text-xs text-n-amber-11"
            >
              {{ t(`PANEL_BLOCKS.MISSING.${missingStep(widget)}`) }}
            </span>
          </button>
          <PanelSelect
            :options="types"
            :label="t('PANEL_BLOCKS.ADD')"
            :placeholder="t('PANEL_BLOCKS.ADD')"
            icon="i-lucide-plus"
            add
            :disabled="form.widgets.length >= 12"
            @update:model-value="add"
          />
          <div class="mt-1 grid gap-1 border-t border-n-weak pt-3">
            <h2 class="m-0 mb-1 text-sm font-medium">
              {{ t('PANEL_CALCULATIONS.TITLE') }}
            </h2>
            <button
              v-for="item in form.calculations"
              :key="item.id"
              type="button"
              class="flex min-w-0 items-center gap-2 rounded-lg p-2 text-start text-sm hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-n-brand"
              :class="{ 'bg-n-alpha-2': selectedCalculation?.id === item.id }"
              :aria-pressed="selectedCalculation?.id === item.id"
              :aria-label="t('PANEL_CALCULATIONS.EDIT') + ': ' + item.name"
              @click="selectedCalculation = item"
            >
              <Icon
                icon="i-lucide-calculator"
                class="size-4 shrink-0 text-n-slate-11"
              />
              <span class="min-w-0 truncate">{{ item.name }}</span>
            </button>
            <PanelSelect
              :label="t('PANEL_CALCULATIONS.ADD')"
              :placeholder="t('PANEL_CALCULATIONS.ADD')"
              :options="
                ['record', 'metric'].map(scope => ({
                  value: scope,
                  label: t(
                    scope === 'record'
                      ? 'PANEL_CALCULATIONS.RECORD'
                      : 'PANEL_CALCULATIONS.METRIC'
                  ),
                }))
              "
              icon="i-lucide-plus"
              add
              :disabled="form.calculations.length >= MAX_CALCULATIONS"
              @update:model-value="createCalculation"
            />
          </div>
        </aside>
        <main class="flex min-w-0 flex-col gap-3">
          <div
            class="grid gap-2 rounded-xl border border-n-weak bg-n-solid-1 px-4 py-3"
          >
            <h2 class="m-0 text-xs font-semibold text-n-slate-11">
              {{ t('PANEL_BLOCKS.PANEL_FILTER') }}
            </h2>
            <BlockFilters
              :model-value="form"
              :channels="channels"
              @update:model-value="updateFilters"
            />
          </div>
          <div class="grid min-w-0 grid-cols-1 gap-3 md:grid-cols-4">
            <template v-for="widget in form.widgets" :key="widget.id">
              <BlockLiveCard
                :widget="widget"
                :definition="definition"
                :editing="!reader"
                :selected="!selectedCalculation && selectedId === widget.id"
                :catalog="catalog"
                @select="!reader && select(widget)"
              />
            </template>
          </div>
          <p
            v-if="!form.widgets.length"
            class="rounded-xl border border-dashed border-n-strong p-8 text-center text-sm text-n-slate-11"
          >
            {{ t('PANEL_BLOCKS.EMPTY') }}
          </p>
        </main>
        <aside
          v-if="!reader"
          class="min-w-0 rounded-xl border border-n-weak bg-n-solid-1 p-3 min-[1200px]:sticky min-[1200px]:top-3 min-[1200px]:max-h-[calc(100dvh-8rem)] min-[1200px]:overflow-y-auto [scrollbar-gutter:stable]"
          :aria-label="
            t(
              selectedCalculation
                ? 'PANEL_CALCULATIONS.EDIT'
                : 'PANEL_BLOCKS.BLOCK'
            )
          "
        >
          <CalculationEditor
            v-if="selectedCalculation"
            :key="selectedCalculation.id"
            :definition="selectedCalculation"
            :catalog="catalog"
            :definitions="form.calculations"
            @update:definitions="updateCalculations"
            @close="selectedCalculation = null"
          />
          <BlockInspector
            v-else-if="selected"
            :key="selected.id"
            :widget="selected"
            :catalog="catalog"
            :channels="channels"
            :panel="form"
            :open-step="openStep"
            @update:widget="updateWidget"
            @update:open-step="openStep = $event"
            @remove="removeDialog.open()"
          />
          <p v-else class="m-0 text-sm text-n-slate-11">
            {{ t('PANEL_BLOCKS.SELECT_HINT') }}
          </p>
        </aside>
      </div>
    </template>
    <Dialog
      ref="removeDialog"
      type="alert"
      :title="t('PANEL_BLOCKS.REMOVE')"
      :description="t('PANEL_BLOCKS.REMOVE_CONFIRM')"
      :confirm-button-label="t('PANEL_BLOCKS.REMOVE')"
      @confirm="remove"
    />
  </div>
</template>
