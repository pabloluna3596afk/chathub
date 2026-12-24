<script setup>
import {
  computed,
  nextTick,
  onMounted,
  ref,
  shallowReactive,
  watch,
} from 'vue';
import { useRoute, useRouter, onBeforeRouteLeave } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useContactOwner } from 'dashboard/composables/useContactOwner';
import { useAdmin } from 'dashboard/composables/useAdmin';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';
import PanelSelect from './components/PanelSelect.vue';
import CalculationEditor from './components/CalculationEditor.vue';
import BlockInspector from './components/BlockInspector.vue';
import PanelCanvas from './components/PanelCanvas.vue';
import BlockLiveCard from './components/BlockLiveCard.vue';
import PanelSharing from './components/PanelSharing.vue';
import BlockFilters from './components/BlockFilters.vue';
import {
  availableRecipes,
  recipeBlock,
  starterBlocks,
  reorderVisibleBlocks,
  readerOverrides,
  blockLayout,
} from './panelWorkspace';
import { serializePanelWidget } from './panelDefinition';
import {
  newBlock,
  missingStep,
  blockTitle,
  blockCalculations,
  calculationKey,
  blockDates,
  blockGroups,
} from './panelBlocks';
import {
  MAX_CALCULATIONS,
  calculationCatalog,
  calculationDependencies,
  calculationType,
} from './panelCalculations';
import { usePanelAutosave } from './usePanelAutosave';

const props = defineProps({ isNew: Boolean });
const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { currentAccount, accountScopedRoute } = useAccount();
const { contactOwnerEnabled } = useContactOwner();
const { isAdmin } = useAdmin();
const canManage = ref(false);
// A panel opens to be read; administrators switch to editing on purpose.
const editing = ref(props.isNew || !!route.query.edit);
const canEdit = computed(() => canManage.value && editing.value);
const panelId = ref(props.isNew ? null : route.params.id);
const lockVersion = ref(null);
const baseCatalog = ref({});
const widgetLimit = ref(0);
const loading = ref(true);
const loadError = ref(null);
const selectedId = ref(null);
const selectedCalculation = ref(null);
const openStep = ref(null);
const rename = ref(false);
const nameDraft = ref('');
const sharingOptions = ref({});
const sharingDialog = ref(null);
const catalogDialog = ref(null);
const editorDialog = ref(null);
const removeDialog = ref(null);
const pendingRemove = ref(null);
const leaveDialog = ref(null);
let resolveLeave = null;
const canvas = ref(null);
const inboxes = useMapGetter('inboxes/getInboxes');
const form = ref({
  schema_version: 2,
  timezone: currentAccount.value.reporting_timezone || 'UTC',
  name: t('PANEL_WORKSPACE.TEMPLATES.support'),
  description: '',
  favorite: false,
  business_hours: false,
  date_preset: 'today',
  custom_since: null,
  custom_until: null,
  date_attribute: '',
  filters: [],
  widgets: [],
  calculations: [],
  sharing: { mode: 'admins' },
});
const viewFilters = ref({
  filters: [],
  date_preset: 'today',
  custom_since: null,
  custom_until: null,
});
const savedFilters = ref([]);
const selected = computed(() =>
  form.value.widgets.find(widget => widget.id === selectedId.value)
);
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
  calculationCatalog(baseCatalog.value, form.value.calculations)
);
const commonContext = computed(() => ({
  schema_version: 2,
  timezone: form.value.timezone,
  business_hours: form.value.business_hours,
}));
const panelContext = computed(() => ({
  ...commonContext.value,
  ...viewFilters.value,
}));
const runOverrides = computed(() =>
  readerOverrides(savedFilters.value, viewFilters.value)
);
const groups = computed(() =>
  ['conversations', 'contacts', 'messages', 'appointments']
    .map(source => ({
      source,
      recipes: availableRecipes(baseCatalog.value).filter(
        recipe => recipe.source === source
      ),
    }))
    .filter(group => group.recipes.length)
);
const complete = computed(
  () =>
    !!form.value.name.trim() &&
    form.value.widgets.length > 0 &&
    !form.value.widgets.some(missingStep)
);
const persist = async snapshot => {
  const { data } = await SavedReportPanelsAPI.update(panelId.value, {
    saved_report_panel: {
      ...snapshot,
      widgets: snapshot.widgets.map(serializePanelWidget),
    },
    expected_lock_version: lockVersion.value,
  });
  lockVersion.value = data.lock_version;
};
const autosave = usePanelAutosave(form, {
  enabled: computed(() => !loading.value && canManage.value && !!panelId.value),
  persist,
  canSave: complete,
});
const { saving, pending, error: saveError, conflict, canUndo } = autosave;
const startEditing = () => {
  if (!pending.value) autosave.reset();
  editing.value = true;
};
const finishEditing = async () => {
  // A rename in progress is confirmed by the blur of its field.
  await nextTick();
  await autosave.saveNow();
  if (pending.value) return;
  autosave.reset();
  selectedId.value = null;
  editing.value = false;
  if (route.query.edit) router.replace({ query: {} });
};
onBeforeRouteLeave(async () => {
  if (!canManage.value) return true;
  await nextTick();
  await autosave.saveNow();
  if (!pending.value) return true;
  leaveDialog.value.open();
  return new Promise(resolve => {
    resolveLeave = resolve;
  });
});
const answerLeave = leave => {
  const resolve = resolveLeave;
  resolveLeave = null;
  leaveDialog.value.close();
  resolve?.(leave);
};
const startRename = () => {
  if (!canEdit.value) return;
  nameDraft.value = form.value.name;
  rename.value = true;
};
// Escape closes the field first, so the blur that follows has nothing to save.
const finishRename = () => {
  if (!rename.value) return;
  rename.value = false;
  const name = nameDraft.value.trim();
  if (name) form.value.name = name;
};
const edit = widget => {
  selectedId.value = widget.id;
  selectedCalculation.value = null;
  openStep.value = null;
  editorDialog.value.open();
};
const add = recipe => {
  if (!canEdit.value || form.value.widgets.length >= widgetLimit.value) return;
  const widget = recipeBlock(recipe, t);
  form.value.widgets.push(widget);
  selectedId.value = widget.id;
  catalogDialog.value.close();
};
const duplicate = widget => {
  if (form.value.widgets.length >= widgetLimit.value) return;
  const copy = {
    ...JSON.parse(JSON.stringify(widget)),
    id: crypto.randomUUID(),
  };
  const index = form.value.widgets.findIndex(item => item.id === widget.id);
  form.value.widgets.splice(index + 1, 0, copy);
  selectedId.value = copy.id;
};
const requestRemoval = widget => {
  pendingRemove.value = widget;
  removeDialog.value.open();
};
const remove = () => {
  form.value.widgets = form.value.widgets.filter(
    widget => widget.id !== pendingRemove.value.id
  );
  pendingRemove.value = null;
  removeDialog.value.close();
  editorDialog.value.close();
};
const resize = (id, layout) => {
  form.value.widgets = form.value.widgets.map(widget =>
    widget.id === id ? { ...widget, layout } : widget
  );
};
const reorder = ids => {
  form.value.widgets = reorderVisibleBlocks(form.value.widgets, ids);
};
const updateWidget = widget => {
  if (widget.layout || widget.block.kind !== 'table')
    widget.layout = blockLayout(widget);
  widget.title = blockTitle(widget, catalog.value, t);
  form.value.widgets.splice(
    form.value.widgets.findIndex(item => item.id === widget.id),
    1,
    widget
  );
};
const createCalculation = scope => {
  selectedCalculation.value = {
    id: crypto.randomUUID(),
    name: '',
    scope,
    expression: { operator: 'subtract', left: {}, right: {} },
  };
};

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
};

const load = async () => {
  loading.value = true;
  loadError.value = null;
  try {
    const [capabilities] = await Promise.all([
      SavedReportPanelsAPI.capabilities(),
      store.dispatch('inboxes/get'),
    ]);
    baseCatalog.value = capabilities.data.blocks;
    widgetLimit.value = capabilities.data.limits.widgets;
    canManage.value = capabilities.data.can_edit !== false && isAdmin.value;
    sharingOptions.value = capabilities.data.sharing_options || {};
    if (props.isNew) {
      if (!canManage.value) {
        loadError.value = 403;
        return;
      }
      form.value.widgets = starterBlocks(baseCatalog.value, t);
      const { data } = await SavedReportPanelsAPI.create({
        saved_report_panel: form.value,
      });
      panelId.value = data.id;
      lockVersion.value = data.lock_version;
      autosave.reset();
      await router.replace(
        accountScopedRoute('report_panels_show', { id: data.id }, { edit: 1 })
      );
      return;
    }
    const { data } = await SavedReportPanelsAPI.show(panelId.value);
    const definition = Object.fromEntries(
      Object.keys(form.value).map(key => [key, data[key] ?? form.value[key]])
    );
    form.value = definition;
    canManage.value = canManage.value && data.can_edit !== false;
    lockVersion.value = data.lock_version;
    savedFilters.value = JSON.parse(JSON.stringify(definition.filters));
    viewFilters.value = {
      filters: JSON.parse(JSON.stringify(definition.filters)),
      date_preset: definition.date_preset,
      custom_since: definition.custom_since,
      custom_until: definition.custom_until,
    };
    autosave.reset();
  } catch (error) {
    loadError.value = error.response?.status || 500;
  } finally {
    loading.value = false;
  }
};
onMounted(load);
</script>

<template>
  <div
    class="min-w-0 bg-crm-menu-light px-4 py-5 text-crm-menu-strong dark:bg-crm-menu-dark dark:text-crm-menu-strong-dark md:px-6"
    data-testid="blocks-editor"
  >
    <header class="mb-3.5 flex min-w-0 flex-wrap items-center gap-2">
      <Button
        intent="tertiary"
        icon="i-lucide-arrow-left"
        :aria-label="t('REPORT_PANELS.BACK')"
        @click="router.push(accountScopedRoute('report_panels_index'))"
      />
      <div class="flex min-w-0 flex-1 items-center gap-2">
        <Input
          v-if="rename && canEdit"
          v-model="nameDraft"
          :aria-label="t('REPORT_PANELS.FIELDS.NAME')"
          size="sm"
          autofocus
          maxlength="120"
          class="w-64 max-w-full"
          @keydown.enter.prevent="finishRename"
          @keydown.esc.stop.prevent="rename = false"
          @blur="finishRename"
        />
        <h1
          v-else
          class="m-0 min-w-0 truncate text-[1.0625rem] font-semibold leading-6"
          @dblclick="startRename"
        >
          {{ form.name }}
        </h1>
        <Button
          v-if="canEdit && !rename"
          intent="tertiary"
          size="sm"
          icon="i-lucide-pencil"
          :aria-label="t('PANEL_BLOCKS.RENAME')"
          @click="startRename"
        />
        <span
          v-if="canEdit && !loading"
          class="hidden whitespace-nowrap text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark lg:inline"
          role="status"
          >{{
            t(
              saving
                ? 'PANEL_SIMPLE.SAVING'
                : pending
                  ? 'PANEL_BLOCKS.DRAFT'
                  : canUndo
                    ? 'PANEL_BLOCKS.SAVED'
                    : 'PANEL_WORKSPACE.EDITING'
            )
          }}</span
        >
      </div>
      <BlockFilters
        :model-value="viewFilters"
        :inboxes="inboxes || []"
        compact
        @update:model-value="viewFilters = $event"
      />
      <Button
        v-if="canEdit && canUndo"
        intent="secondary"
        size="sm"
        icon="i-lucide-undo-2"
        :label="t('PANEL_SIMPLE.UNDO')"
        @click="autosave.undo"
      />
      <Button
        v-if="canEdit"
        intent="secondary"
        size="sm"
        icon="i-lucide-plus"
        :label="t('PANEL_SIMPLE.ADD_DATA')"
        :disabled="loading || form.widgets.length >= widgetLimit"
        @click="catalogDialog.open()"
      />
      <Button
        v-if="canManage && !editing"
        intent="secondary"
        size="sm"
        icon="i-lucide-share-2"
        :label="t('PANEL_WORKSPACE.SHARE')"
        :disabled="loading"
        @click="sharingDialog.open()"
      />
      <Button
        v-if="canManage && !editing"
        intent="secondary"
        size="sm"
        icon="i-lucide-pencil"
        :label="t('PANEL_WORKSPACE.EDIT')"
        :disabled="loading"
        @click="startEditing"
      />
      <Button
        v-if="canEdit"
        size="sm"
        :label="t('PANEL_WORKSPACE.DONE')"
        :disabled="loading"
        @click="finishEditing"
      />
    </header>
    <div
      v-if="saveError || (canEdit && !complete && !loading)"
      class="mb-3 flex items-center gap-2 text-xs text-n-ruby-11"
      role="alert"
    >
      {{
        t(
          saveError
            ? conflict
              ? 'REPORT_PANELS.CONFLICT'
              : 'PANEL_BLOCKS.SAVE_ERROR'
            : 'PANEL_BLOCKS.SAVE_CARDS_REQUIRED'
        )
      }}
      <Button
        intent="tertiary"
        size="xs"
        :label="t('PANEL_BLOCKS.RETRY')"
        @click="conflict ? load() : autosave.saveNow()"
      />
    </div>
    <Spinner v-if="loading" />
    <div
      v-else-if="loadError"
      class="grid justify-items-start gap-2 text-sm text-n-ruby-11"
      role="alert"
    >
      {{
        t(
          loadError === 403
            ? 'PANEL_BLOCKS.FORBIDDEN'
            : 'PANEL_BLOCKS.CARD_ERROR'
        )
      }}<Button
        intent="secondary"
        :label="t('PANEL_BLOCKS.RETRY')"
        @click="load"
      />
    </div>
    <PanelCanvas
      v-else
      :key="canEdit ? 'edit' : 'read'"
      ref="canvas"
      :widgets="form.widgets"
      :widget-limit="widgetLimit"
      :selected-id="selectedId"
      :editing="canEdit"
      :common-context="commonContext"
      :panel-context="panelContext"
      :calculations="calculationDefinitions"
      :catalog="baseCatalog"
      :saved-panel-id="canEdit ? null : panelId"
      :overrides="runOverrides"
      @edit="edit"
      @duplicate="duplicate"
      @remove="requestRemoval"
      @reorder="reorder"
      @resize="resize"
      @interaction-start="autosave.beginInteraction"
      @interaction-end="autosave.endInteraction()"
      @interaction-cancel="autosave.endInteraction(true)"
    />
    <Dialog
      v-if="canEdit"
      ref="catalogDialog"
      body-scroll
      :title="t('PANEL_SIMPLE.ADD_DATA')"
      :show-confirm-button="false"
      :show-cancel-button="false"
      show-close-button
    >
      <section
        v-for="group in groups"
        :key="group.source"
        class="mb-4 last:mb-0"
      >
        <h2
          class="mb-2 text-[0.8125rem] font-medium text-crm-menu-text dark:text-crm-menu-text-dark"
        >
          {{ t(`PANEL_BLOCKS.SOURCES.${group.source}`) }}
        </h2>
        <div class="grid grid-cols-2 gap-2 sm:grid-cols-3">
          <button
            v-for="recipe in group.recipes"
            :key="recipe.id"
            type="button"
            class="flex min-h-20 min-w-0 flex-col items-start justify-start gap-2 rounded-lg p-3 text-start text-[0.8125rem] focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
            :class="CRM_RAISED_SURFACE"
            :disabled="form.widgets.length >= widgetLimit"
            @click="add(recipe)"
          >
            <Icon
              :icon="
                recipe.kind === 'number'
                  ? 'i-lucide-hash'
                  : recipe.kind === 'bars'
                    ? 'i-lucide-chart-column'
                    : 'i-lucide-list'
              "
              class="size-5 text-n-brand"
            />
            <span>{{
              recipe.title
                ? t(`PANEL_SIMPLE.${recipe.title}`)
                : t(`PANEL_BLOCKS.CALCULATIONS.${recipe.calculation}`)
            }}</span>
          </button>
        </div>
      </section>
    </Dialog>
    <Dialog
      v-if="canEdit"
      ref="editorDialog"
      body-scroll
      width="2xl"
      :title="t('PANEL_SIMPLE.ACTIONS.edit')"
      :show-confirm-button="false"
      :show-cancel-button="false"
      show-close-button
    >
      <template v-if="selectedCalculation">
        <CalculationEditor
          :key="selectedCalculation.id"
          :definition="selectedCalculation"
          :catalog="catalog"
          :definitions="form.calculations"
          @update:definitions="updateCalculations"
          @update:draft="selectedCalculation = $event"
          @saved="selectedCalculation = $event"
          @close="selectedCalculation = null"
        />
        <BlockLiveCard
          v-if="calculationPreview"
          class="mt-4 min-h-36"
          :widget="calculationPreview"
          :definition="panelContext"
          :calculations="previewCalculations"
          :catalog="baseCatalog"
          expanded
        />
      </template>
      <template v-else-if="selected">
        <BlockInspector
          :key="selected.id"
          :widget="selected"
          :can-remove="form.widgets.length > 1"
          :catalog="catalog"
          :inboxes="inboxes || []"
          :panel="form"
          :open-step="openStep"
          @update:widget="updateWidget"
          @update:open-step="openStep = $event"
          @remove="requestRemoval(selected)"
        />
        <section class="mt-6">
          <h2 class="mb-2 text-sm font-medium">
            {{ t('PANEL_CALCULATIONS.TITLE') }}
          </h2>
          <Button
            v-for="calculation in form.calculations"
            :key="calculation.id"
            intent="tertiary"
            class="-ms-1 !px-1"
            :label="calculation.name"
            @click="selectedCalculation = calculation"
          />
          <PanelSelect
            :label="t('PANEL_CALCULATIONS.ADD')"
            :options="
              ['record', 'metric'].map(value => ({
                value,
                label: t(
                  value === 'record'
                    ? 'PANEL_CALCULATIONS.RECORD'
                    : 'PANEL_CALCULATIONS.METRIC'
                ),
              }))
            "
            :disabled="form.calculations.length >= MAX_CALCULATIONS"
            @update:model-value="createCalculation"
          />
        </section>
      </template>
    </Dialog>
    <PanelSharing
      v-if="canManage"
      ref="sharingDialog"
      :sharing="form.sharing"
      :options="sharingOptions"
      @update="form.sharing = $event"
    />
    <Dialog
      v-if="canEdit"
      ref="removeDialog"
      type="alert"
      :title="t('PANEL_BLOCKS.REMOVE_CARD')"
      :description="t('PANEL_SIMPLE.REMOVE_CONFIRM')"
      :confirm-button-label="t('PANEL_BLOCKS.REMOVE_CARD')"
      @confirm="remove"
    />
    <!-- Sharing also saves while reading, so a failed save must be able to ask here. -->
    <Dialog
      v-if="canManage"
      ref="leaveDialog"
      type="alert"
      :title="t('PANEL_WORKSPACE.LEAVE_TITLE')"
      :description="t('PANEL_WORKSPACE.LEAVE_HINT')"
      :confirm-button-label="t('PANEL_WORKSPACE.LEAVE_CONFIRM')"
      @confirm="answerLeave(true)"
      @close="answerLeave(false)"
    />
  </div>
</template>
