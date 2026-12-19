<script setup>
import { computed, onMounted, ref, shallowReactive, watch } from 'vue';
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
import {
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
} from 'dashboard/helper/chatActionMenu';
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
  cardTypeLabel,
  valueTypeLabel,
  resultDateRange,
} from './panelBlocks';
import {
  MAX_CALCULATIONS,
  calculationCatalog,
  calculationDependencies,
  calculationType,
} from './panelCalculations';
const props = defineProps({
  isNew: { type: Boolean, default: false },
  initialReader: { type: Boolean, default: false },
});
const { t, locale } = useI18n();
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
const widgetLimit = ref(0);
const calculationDefinitions = shallowReactive(new Map());
watch(
  () => form.value.calculations,
  definitions => {
    const ids = new Set(definitions.map(item => item.id));
    calculationDefinitions.forEach((_item, id) => {
      if (!ids.has(id)) calculationDefinitions.delete(id);
    });
    definitions.forEach(item => calculationDefinitions.set(item.id, item));
  },
  { immediate: true }
);
const catalog = computed(() =>
  calculationCatalog(baseCatalog.value, form.value.calculations || [])
);
const lockVersion = ref(null);
const selectedId = ref(null);
const openStep = ref(null);
const selectedCalculation = ref(null);
const reader = ref(props.initialReader);
const panelRange = ref(null);
const mobileNavigation = ref(null);
const previewElement = ref(null);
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
const calculationPreviewBase = newBlock('number');
const previewCalculations = computed(
  () =>
    new Map([
      ...form.value.calculations
        .filter(item => item.id !== selectedCalculation.value?.id)
        .map(item => [item.id, item]),
      ...(selectedCalculation.value
        ? [[selectedCalculation.value.id, selectedCalculation.value]]
        : []),
    ])
);
const calculationPreview = computed(() => {
  const draft = selectedCalculation.value;
  if (!draft) return null;
  const definitions = [...previewCalculations.value.values()];
  let result;
  try {
    result = calculationType(draft, definitions, baseCatalog.value);
  } catch {
    result = null;
  }
  const recordOperation = result?.unit === 'percent' ? 'avg' : 'sum';
  const widget = {
    ...calculationPreviewBase,
    id: `calculation-${draft.id}`,
    title:
      draft.name ||
      t(
        draft.scope === 'record'
          ? 'PANEL_CALCULATIONS.RECORD'
          : 'PANEL_CALCULATIONS.METRIC'
      ),
    block: {
      ...calculationPreviewBase.block,
      data_source: 'calculated',
      calculation: result ? draft.id : null,
      operation: draft.scope === 'record' ? recordOperation : null,
      decimals: 2,
    },
  };
  if (result)
    widget.date_basis = blockDates(
      calculationCatalog(baseCatalog.value, definitions),
      widget.block,
      t
    )[0].value;
  return widget;
});
const visibleWidgets = computed(() => {
  if (reader.value) return form.value.widgets;
  const active = calculationPreview.value || selected.value;
  return active ? [active] : [];
});
const incomplete = computed(
  () => form.value.widgets.filter(widget => missingStep(widget)).length
);
const types = computed(() =>
  BLOCK_TYPES.map(type => ({
    value: type.kind,
    label:
      type.kind === 'number'
        ? t('PANEL_BLOCKS.NUMBER_GENERIC')
        : t(`PANEL_BLOCKS.TYPES.${type.kind}`),
    icon: type.icon,
  }))
);
const commonContext = computed(() => ({
  schema_version: 2,
  timezone: form.value.timezone,
  business_hours: form.value.business_hours,
}));
const panelContext = computed(() => ({
  ...commonContext.value,
  filters: form.value.filters,
  date_preset: form.value.date_preset,
  custom_since: form.value.custom_since,
  custom_until: form.value.custom_until,
}));
watch(panelContext, () => {
  panelRange.value = null;
});
const navigationOptions = computed(() => [
  ...form.value.widgets.map(widget => ({
    value: `card:${widget.id}`,
    label: widget.title,
    tag: t('PANEL_BLOCKS.CARD'),
  })),
  ...form.value.calculations.map(item => ({
    value: `calculation:${item.id}`,
    label: item.name,
    tag: t('PANEL_CALCULATIONS.TITLE'),
  })),
]);
const select = widget => {
  selectedId.value = widget.id;
  openStep.value = null;
  selectedCalculation.value = null;
};
const selectNavigation = key => {
  if (key.startsWith('card:')) {
    select(form.value.widgets.find(widget => widget.id === key.slice(5)));
  } else {
    selectedCalculation.value = form.value.calculations.find(
      item => item.id === key.slice(12)
    );
  }
};
const calculationTypes = computed(() =>
  ['record', 'metric'].map(value => ({
    value,
    label: t(
      value === 'record'
        ? 'PANEL_CALCULATIONS.RECORD'
        : 'PANEL_CALCULATIONS.METRIC'
    ),
  }))
);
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
  const previous = new Map(
    form.value.calculations.map(item => [item.id, item])
  );
  const next = new Map(values.map(item => [item.id, item]));
  const changed = new Set(
    [...previous.keys(), ...next.keys()].filter(
      id => previous.get(id) !== next.get(id)
    )
  );
  const affected = new Set(changed);
  [...previous.keys(), ...next.keys()].forEach(id => {
    if (
      [
        ...calculationDependencies(id, previous),
        ...calculationDependencies(id, next),
      ].some(item => changed.has(item.id))
    )
      affected.add(id);
  });
  form.value.calculations = values;
  const options = blockCalculations(catalog.value, 'calculated', t);
  form.value.widgets = form.value.widgets.map(current => {
    if (
      current.block.data_source !== 'calculated' ||
      !affected.has(current.block.calculation)
    )
      return current;
    const widget = { ...current, block: { ...current.block } };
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
    return widget;
  });
  saved.value = false;
};
const remove = () => {
  form.value.widgets = form.value.widgets.filter(
    widget => widget.id !== selectedId.value
  );
  if (form.value.widgets.length) select(form.value.widgets[0]);
  else selectedId.value = null;
  removeDialog.value.close();
  saved.value = false;
};
const save = async () => {
  saveError.value = '';
  if (!form.value.name.trim() || !form.value.widgets.length) {
    saveError.value = t('PANEL_BLOCKS.SAVE_CARDS_REQUIRED');
    return;
  }
  saving.value = true;
  try {
    const payload = {
      saved_report_panel: {
        ...form.value,
        widgets: form.value.widgets.map(serializePanelWidget),
      },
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
    widgetLimit.value = capabilities.data.limits.widgets;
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
      {{ t(forbidden ? 'PANEL_BLOCKS.FORBIDDEN' : 'PANEL_BLOCKS.CARD_ERROR')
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
            ? t('PANEL_BLOCKS.READER_FILTER_HINT')
            : incomplete
              ? t('PANEL_BLOCKS.CARDS_INCOMPLETE', { count: incomplete })
              : t('PANEL_BLOCKS.CARDS_COMPLETE')
        }}
      </p>
      <div
        class="sticky top-0 z-20 flex min-w-0 flex-wrap items-center gap-3 rounded-xl border border-n-weak bg-n-solid-1 px-3 py-2"
        data-testid="panel-filter"
      >
        <h2 class="m-0 text-xs font-medium text-n-slate-11">
          {{ t('PANEL_BLOCKS.GENERAL_FILTER') }}
        </h2>
        <BlockFilters
          :model-value="form"
          :inboxes="inboxes || []"
          compact
          @update:model-value="updateFilters"
        />
        <p
          class="m-0 break-words text-xs text-n-slate-11"
          data-testid="panel-date-range"
        >
          {{
            panelRange
              ? resultDateRange(panelRange, locale)
              : t('PANEL_BLOCKS.TIMEZONE', { timezone: form.timezone })
          }}
        </p>
      </div>
      <div
        v-if="!reader"
        ref="mobileNavigation"
        class="grid min-w-0 scroll-mt-48 gap-2 [@media(min-width:68.75rem)]:hidden"
        data-testid="mobile-panel-navigation"
      >
        <div class="flex min-w-0 items-end gap-2">
          <PanelSelect
            class="min-w-0 flex-1"
            :label="t('PANEL_BLOCKS.EDIT_SELECTION')"
            :options="navigationOptions"
            :model-value="
              selectedCalculation
                ? `calculation:${selectedCalculation.id}`
                : `card:${selectedId}`
            "
            :search="navigationOptions.length > 6"
            @update:model-value="selectNavigation"
          />
          <Button
            intent="link"
            size="sm"
            :label="t('PANEL_BLOCKS.SHOW_RESULT')"
            @click="previewElement.scrollIntoView({ block: 'start' })"
          />
        </div>
        <div class="grid grid-cols-2 gap-2">
          <PanelSelect
            :options="types"
            :label="t('PANEL_BLOCKS.ADD_CARD')"
            :placeholder="t('PANEL_BLOCKS.ADD_CARD')"
            icon="i-lucide-plus"
            add
            :disabled="form.widgets.length >= widgetLimit"
            @update:model-value="add"
          />
          <PanelSelect
            :options="calculationTypes"
            :label="t('PANEL_CALCULATIONS.ADD')"
            :placeholder="t('PANEL_CALCULATIONS.ADD')"
            icon="i-lucide-plus"
            add
            :disabled="form.calculations.length >= MAX_CALCULATIONS"
            @update:model-value="createCalculation"
          />
        </div>
      </div>
      <div
        class="grid min-w-0 items-start gap-3"
        :class="
          reader
            ? 'w-full'
            : '[@media(min-width:68.75rem)]:grid-cols-[14rem_minmax(0,1fr)_minmax(0,1fr)] [@media(min-width:90rem)]:grid-cols-[16.25rem_28.5rem_minmax(0,1fr)]'
        "
      >
        <aside
          v-if="!reader"
          class="hidden min-w-0 max-h-[calc(100dvh-12rem)] gap-0 overflow-y-auto rounded-xl border border-n-weak bg-n-solid-1 p-1.5 [@media(min-width:68.75rem)]:grid [@media(min-width:68.75rem)]:sticky [@media(min-width:68.75rem)]:top-16 [scrollbar-gutter:stable]"
          :aria-label="t('PANEL_BLOCKS.CARDS')"
        >
          <h2 class="m-0 px-2.5 py-1.5 text-[0.8125rem] leading-4 font-medium">
            {{ t('PANEL_BLOCKS.CARDS') }}
          </h2>
          <button
            v-for="widget in form.widgets"
            :key="widget.id"
            v-memo="[
              widget,
              !selectedCalculation && selectedId === widget.id,
              locale,
            ]"
            type="button"
            class="min-w-0 flex-col !items-stretch !gap-0.5 focus-visible:outline focus-visible:outline-n-brand"
            :class="[
              CHAT_ACTION_MENU_ROW_CLASS,
              CHAT_ACTION_MENU_NEUTRAL_CLASS,
              {
                'bg-n-alpha-2':
                  !selectedCalculation && selectedId === widget.id,
              },
            ]"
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
              <span
                class="min-w-0 flex-1 whitespace-normal break-words text-start"
                >{{ widget.title }}</span
              >
              <span
                class="size-2 shrink-0 rounded-full"
                :class="missingStep(widget) ? 'bg-n-amber-9' : 'bg-n-teal-9'"
              />
            </span>
            <span
              v-if="widget.block.kind !== 'text'"
              class="ms-6 block whitespace-normal break-words text-xs leading-4 text-n-slate-11"
            >
              {{
                widget.block.kind === 'number'
                  ? cardTypeLabel(widget.block, catalog, t)
                  : cardTypeLabel(widget.block, catalog, t) +
                    ' · ' +
                    valueTypeLabel(widget.block, catalog, t)
              }}
            </span>
            <span
              v-if="missingStep(widget)"
              class="ms-6 block whitespace-normal text-xs leading-4 text-n-amber-11"
            >
              {{ t(`PANEL_BLOCKS.MISSING.${missingStep(widget)}`) }}
            </span>
          </button>
          <PanelSelect
            :options="types"
            :label="t('PANEL_BLOCKS.ADD_CARD')"
            :placeholder="t('PANEL_BLOCKS.ADD_CARD')"
            icon="i-lucide-plus"
            add
            :disabled="form.widgets.length >= widgetLimit"
            @update:model-value="add"
          />
          <div class="mt-1.5 grid gap-0 border-t border-n-weak pt-1.5">
            <h2
              class="m-0 px-2.5 py-1.5 text-[0.8125rem] leading-4 font-medium"
            >
              {{ t('PANEL_CALCULATIONS.TITLE') }}
            </h2>
            <button
              v-for="item in form.calculations"
              :key="item.id"
              type="button"
              class="min-w-0 focus-visible:outline focus-visible:outline-n-brand"
              :class="[
                CHAT_ACTION_MENU_ROW_CLASS,
                CHAT_ACTION_MENU_NEUTRAL_CLASS,
                { 'bg-n-alpha-2': selectedCalculation?.id === item.id },
              ]"
              :aria-pressed="selectedCalculation?.id === item.id"
              :aria-label="t('PANEL_CALCULATIONS.EDIT') + ': ' + item.name"
              @click="selectedCalculation = item"
            >
              <Icon
                icon="i-lucide-calculator"
                class="size-4 shrink-0 text-n-slate-11"
              />
              <span class="min-w-0 whitespace-normal break-words">{{
                item.name
              }}</span>
            </button>
            <PanelSelect
              :label="t('PANEL_CALCULATIONS.ADD')"
              :placeholder="t('PANEL_CALCULATIONS.ADD')"
              :options="calculationTypes"
              icon="i-lucide-plus"
              add
              :disabled="form.calculations.length >= MAX_CALCULATIONS"
              @update:model-value="createCalculation"
            />
          </div>
        </aside>
        <aside
          v-if="!reader"
          class="min-w-0 rounded-xl border border-n-weak bg-n-solid-1 p-3 [@media(min-width:68.75rem)]:sticky [@media(min-width:68.75rem)]:top-16 [@media(min-width:68.75rem)]:max-h-[calc(100dvh-10rem)] [@media(min-width:68.75rem)]:overflow-y-auto [scrollbar-gutter:stable]"
          :aria-label="
            t(
              selectedCalculation
                ? 'PANEL_CALCULATIONS.EDIT'
                : 'PANEL_BLOCKS.CARD'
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
            @update:draft="selectedCalculation = $event"
            @saved="selectedCalculation = $event"
            @close="selectedCalculation = null"
          />
          <BlockInspector
            v-else-if="selected"
            :key="selected.id"
            :widget="selected"
            :catalog="catalog"
            :inboxes="inboxes || []"
            :panel="form"
            :open-step="openStep"
            @update:widget="updateWidget"
            @update:open-step="openStep = $event"
            @remove="removeDialog.open()"
          />
          <p v-else class="m-0 text-sm text-n-slate-11">
            {{ t('PANEL_BLOCKS.SELECT_CARD_HINT') }}
          </p>
        </aside>
        <main
          ref="previewElement"
          class="flex min-w-0 scroll-mt-48 flex-col gap-3"
          :class="
            !reader
              ? '[@media(min-width:68.75rem)]:sticky [@media(min-width:68.75rem)]:top-16'
              : ''
          "
        >
          <div v-if="!reader" class="flex items-center justify-between gap-2">
            <h2 class="m-0 text-sm font-medium">
              {{ t('PANEL_BLOCKS.PREVIEW') }}
            </h2>
            <Button
              class="[@media(min-width:68.75rem)]:hidden"
              intent="link"
              size="sm"
              :label="t('PANEL_BLOCKS.BACK_TO_CONFIGURATION')"
              @click="mobileNavigation.scrollIntoView({ block: 'start' })"
            />
          </div>
          <div
            class="grid min-w-0 grid-cols-1 content-start items-start justify-items-stretch gap-3"
            :class="{ 'md:grid-cols-4': reader }"
            data-testid="panel-canvas"
          >
            <BlockLiveCard
              v-for="widget in visibleWidgets"
              :key="widget.id"
              v-memo="[
                widget,
                !selectedCalculation && selectedId === widget.id,
                reader,
                baseCatalog,
                widget.filter_scope === 'custom' ? commonContext : panelContext,
              ]"
              :widget="widget"
              :definition="
                widget.filter_scope === 'custom' ? commonContext : panelContext
              "
              :calculations="
                selectedCalculation
                  ? previewCalculations
                  : calculationDefinitions
              "
              :expanded="!reader"
              :editing="!reader"
              :selected="!reader"
              :catalog="baseCatalog"
              @context="panelRange = $event"
            />
          </div>
          <p
            v-if="!visibleWidgets.length"
            class="rounded-xl border border-dashed border-n-strong p-8 text-center text-sm text-n-slate-11"
          >
            {{
              t(
                form.widgets.length
                  ? 'PANEL_BLOCKS.SELECT_CARD_HINT'
                  : 'PANEL_BLOCKS.CARDS_EMPTY'
              )
            }}
          </p>
        </main>
      </div>
    </template>
    <Dialog
      ref="removeDialog"
      type="alert"
      :title="t('PANEL_BLOCKS.REMOVE_CARD')"
      :description="t('PANEL_BLOCKS.REMOVE_CARD_CONFIRM')"
      :confirm-button-label="t('PANEL_BLOCKS.REMOVE_CARD')"
      @confirm="remove"
    />
  </div>
</template>
