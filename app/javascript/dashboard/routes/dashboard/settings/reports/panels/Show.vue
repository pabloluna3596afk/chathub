<script setup>
import { computed, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useLocale } from 'shared/composables/useLocale';
import { useStore } from 'dashboard/composables/store';
import { useMapGetter } from 'dashboard/composables/store.js';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import PanelHeader from './components/PanelHeader.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PanelWidgetCard from './components/PanelWidgetCard.vue';
import BlockPanelEditor from './Edit.vue';
import PanelScopeSummary from './components/PanelScopeSummary.vue';
import PanelConditions from './components/PanelConditions.vue';
import { buildPanelTemplate } from './panelTemplates';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import { generateFileName } from 'dashboard/helper/downloadHelper';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import WootDatePicker from 'dashboard/components/ui/DatePicker/DatePicker.vue';
import { DATE_RANGE_TYPES } from 'dashboard/components/ui/DatePicker/helpers/DatePickerHelper';
import {
  panelPresetToRangeType,
  panelRangeToPickerDates,
  panelPickerRangeToUnix,
  panelReportingToday,
  formatPanelDate,
  panelTimezoneOffset,
  widgetSizeClass,
} from './panelConstants';
import fromUnixTime from 'date-fns/fromUnixTime';

const { t, te } = useI18n();
const { resolvedLocale: locale } = useLocale();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { accountScopedRoute, currentAccount, isCloudFeatureEnabled } =
  useAccount();

const contactAttributes = useMapGetter('attributes/getContactAttributes');
const conversationAttributes = useMapGetter(
  'attributes/getConversationAttributes'
);

const loading = ref(true);
const running = ref(false);
const runError = ref('');
const panel = ref(null);
const hasBlockWidgets = computed(() =>
  panel.value?.widgets.some(widget => widget.type === 'block')
);
const loadError = ref(false);
const permissionDenied = ref(false);
const exporting = ref(false);
const exportError = ref(false);
const downloaded = ref(false);
const runRequest = useAbortableRequest();
let runVersion = 0;
let loadVersion = 0;
const isTemplate = computed(() => Boolean(route.params.template));

// A table of conversations or contacts carries personal data, so exporting it also needs the customer-data switch.
const hasDetailTables = computed(() =>
  (panel.value?.widgets || []).some(widget =>
    ['conversations', 'contacts'].includes(widget.table_kind)
  )
);

// Super admin can turn report downloads off for this account; the panel itself
// stays viewable, only taking it out of the tool is blocked.
const canExportPanel = computed(
  () =>
    !isTemplate.value &&
    isCloudFeatureEnabled(FEATURE_FLAGS.REPORT_EXPORT) &&
    (!hasDetailTables.value ||
      isCloudFeatureEnabled(FEATURE_FLAGS.CUSTOMER_DATA_EXPORT))
);
const runResult = ref(null);
const viewDateRange = ref([new Date(), new Date()]);
const viewRangeType = ref(DATE_RANGE_TYPES.CUSTOM_RANGE);
const usingOverride = ref(false);
const retryingIds = ref(new Set());
const temporaryConditions = ref([]);
const temporaryFields = ref([]);
const fieldIdentity = field =>
  `${field.custom_attribute_type || 'conversation'}:${field.attribute_key}`;

const panelId = computed(() => route.params.id);

const ATTR_TYPE_MAP = {
  0: 'text',
  1: 'number',
  2: 'currency',
  3: 'percent',
  4: 'link',
  5: 'date',
  6: 'list',
  7: 'checkbox',
  8: 'datetime',
};

const normalizeAttrDisplayType = attr => {
  const raw =
    attr?.attributeDisplayType ?? attr?.attribute_display_type ?? 'text';
  if (typeof raw === 'number') return ATTR_TYPE_MAP[raw] || 'text';
  return String(raw);
};

const attributeLabels = computed(() => {
  const map = {};
  (conversationAttributes.value || []).forEach(attr => {
    const key = attr.attributeKey || attr.attribute_key;
    const name = attr.attributeDisplayName || attr.attribute_display_name;
    map[key] = name;
    map[`ca:${key}`] = name;
  });
  (contactAttributes.value || []).forEach(attr => {
    const key = attr.attributeKey || attr.attribute_key;
    const name = attr.attributeDisplayName || attr.attribute_display_name;
    map[key] = name;
    map[`contact_ca:${key}`] = name;
  });
  return map;
});

const attributeTypes = computed(() => {
  const map = {};
  (conversationAttributes.value || []).forEach(attr => {
    const key = attr.attributeKey || attr.attribute_key;
    const type = normalizeAttrDisplayType(attr);
    map[key] = type;
    map[`ca:${key}`] = type;
  });
  (contactAttributes.value || []).forEach(attr => {
    const key = attr.attributeKey || attr.attribute_key;
    const type = normalizeAttrDisplayType(attr);
    map[key] = type;
    map[`contact_ca:${key}`] = type;
  });
  return map;
});

const resultByWidgetId = computed(() => {
  const map = {};
  (runResult.value?.widgets || []).forEach(widget => {
    map[widget.id] = widget;
  });
  return map;
});

const temporaryFieldLabel = field => {
  const prefix =
    field.custom_attribute_type === 'contact_attribute' ? 'contact_ca:' : 'ca:';
  const key = `REPORT_PANELS.SCOPE.FILTER_NAMES.${field.attribute_key}`;
  return (
    attributeLabels.value[prefix + field.attribute_key] ||
    (te(key) ? t(key) : field.attribute_key)
  );
};
const temporaryFieldValues = field => {
  const entity = ['contact', 'contact_attribute'].includes(
    field.custom_attribute_type
  )
    ? 'contact'
    : 'conversation';
  const key = `${entity}:${field.attribute_key}`;
  const context = runResult.value?.widgets.find(
    widget => widget.context?.display_values?.[key]
  )?.context;
  return (context?.display_values[key] || field.values).join(', ');
};

const rangeDescription = computed(() => {
  if (panel.value?.description) return panel.value.description;
  if (usingOverride.value || panel.value?.date_preset === 'custom') {
    const since = runResult.value?.since;
    const until = runResult.value?.until;
    if (since && until) {
      return `${formatPanelDate(fromUnixTime(since), locale.value)} → ${formatPanelDate(
        fromUnixTime(until),
        locale.value
      )}`;
    }
    return t('REPORT_PANELS.DATE_PRESETS.CUSTOM');
  }
  const key = panel.value?.date_preset?.toUpperCase();
  return key ? t(`REPORT_PANELS.DATE_PRESETS.${key}`) : '';
});

const runParams = () => {
  const params = {
    timezone_offset: panelTimezoneOffset(panel.value.reporting_timezone),
  };
  if (panel.value.schema_version === 2) {
    const overrides = { filters: temporaryFields.value };
    if (usingOverride.value) {
      const [since, until] = panelPickerRangeToUnix(
        viewDateRange.value,
        panel.value.reporting_timezone
      );
      overrides.range = {
        date_preset: 'custom',
        custom_since: since,
        custom_until: until,
      };
    }
    return { overrides };
  }
  if (usingOverride.value) {
    [params.since, params.until] = panelPickerRangeToUnix(
      viewDateRange.value,
      panel.value.reporting_timezone
    );
  }
  return params;
};

const runPanel = async () => {
  runVersion += 1;
  const version = runVersion;
  running.value = true;
  runResult.value = null;
  runError.value = '';
  exportError.value = false;
  downloaded.value = false;
  try {
    const response = await runRequest.run(signal =>
      isTemplate.value
        ? SavedReportPanelsAPI.preview(
            { saved_report_panel: panel.value, ...runParams() },
            { signal }
          )
        : SavedReportPanelsAPI.run(panelId.value, runParams(), { signal })
    );
    if (!response || version !== runVersion) return;
    const { data } = response;
    runResult.value = data;
  } catch (error) {
    if (version !== runVersion) return;
    runError.value = t(
      error.response?.status === 403
        ? 'REPORT_PANELS.V2.FORBIDDEN'
        : 'REPORT_PANELS.ERRORS.RUN'
    );
    useAlert(runError.value);
  } finally {
    if (version === runVersion) running.value = false;
  }
};

const updateTemporary = conditions => {
  const changes = new Map(
    temporaryFields.value.map(field => [fieldIdentity(field), field])
  );
  temporaryConditions.value.forEach(field => {
    if (
      !conditions.some(next => fieldIdentity(next) === fieldIdentity(field))
    ) {
      changes.set(fieldIdentity(field), {
        attribute_key: field.attribute_key,
        custom_attribute_type: field.custom_attribute_type,
        operation: 'remove',
      });
    }
  });
  conditions.forEach(field =>
    changes.set(fieldIdentity(field), { ...field, operation: 'set' })
  );
  temporaryFields.value = [...changes.values()];
  temporaryConditions.value = conditions;
  runPanel();
};
const retryWidget = async widget => {
  const version = runVersion;
  retryingIds.value.add(widget.id);
  try {
    const response = await runRequest.run(signal =>
      SavedReportPanelsAPI.run(
        panelId.value,
        { ...runParams(), widget_id: widget.id },
        { signal }
      )
    );
    if (!response || version !== runVersion) return;
    runResult.value.widgets = [
      ...runResult.value.widgets.filter(result => result.id !== widget.id),
      ...response.data.widgets,
    ];
  } catch (error) {
    if (version === runVersion && runResult.value) {
      runResult.value.widgets = runResult.value.widgets.map(result =>
        result.id === widget.id
          ? {
              ...result,
              state: 'error',
              error:
                error.response?.status === 403
                  ? 'permission_denied'
                  : 'calculation_failed',
              value: null,
            }
          : result
      );
    }
  } finally {
    retryingIds.value.delete(widget.id);
  }
};
const resetField = field => {
  temporaryFields.value = temporaryFields.value.filter(
    item => fieldIdentity(item) !== fieldIdentity(field)
  );
  temporaryConditions.value = temporaryConditions.value.filter(
    item => fieldIdentity(item) !== fieldIdentity(field)
  );
  runPanel();
};

const load = async () => {
  loadVersion += 1;
  const version = loadVersion;
  runVersion += 1;
  runRequest.abort();
  loading.value = true;
  loadError.value = false;
  permissionDenied.value = false;
  panel.value = null;
  runResult.value = null;
  try {
    await Promise.all(
      [
        'attributes/get',
        'agents/get',
        'inboxes/get',
        'teams/get',
        'labels/get',
        'campaigns/get',
      ].map(action => store.dispatch(action))
    );
    if (version !== loadVersion) return;
    let data;
    if (isTemplate.value) {
      data = buildPanelTemplate(route.params.template, t, {
        ...route.query,
        attributes: conversationAttributes.value || [],
      });
      if (!data) throw new Error('Invalid panel template');
      data.reporting_timezone = currentAccount.value.reporting_timezone;
    } else {
      ({ data } = await SavedReportPanelsAPI.show(panelId.value));
    }
    if (version !== loadVersion) return;
    panel.value = data;
    viewDateRange.value = panelRangeToPickerDates(data);
    viewRangeType.value = panelPresetToRangeType(data.date_preset);
    usingOverride.value = false;
    temporaryConditions.value = [];
    temporaryFields.value = [];
    if (!hasBlockWidgets.value) await runPanel();
  } catch (error) {
    if (version !== loadVersion) return;
    loadError.value = true;
    permissionDenied.value = error.response?.status === 403;
    useAlert(t('REPORT_PANELS.ERRORS.LOAD'));
  } finally {
    if (version === loadVersion) loading.value = false;
  }
};

const onViewDateChange = value => {
  const [startDate, endDate, rangeType] = value;
  viewDateRange.value = [startDate, endDate];
  viewRangeType.value = rangeType || DATE_RANGE_TYPES.CUSTOM_RANGE;
  usingOverride.value = true;
  runPanel();
};

const resetToSavedRange = () => {
  if (!panel.value) return;
  viewDateRange.value = panelRangeToPickerDates(panel.value);
  viewRangeType.value = panelPresetToRangeType(panel.value.date_preset);
  usingOverride.value = false;
  temporaryConditions.value = [];
  temporaryFields.value = [];
  runPanel();
};

const editPanel = () => {
  if (isTemplate.value) {
    const range = usingOverride.value ? runParams() : {};
    const query = { template: route.params.template, ...route.query };
    if (usingOverride.value) {
      query.since = String(range.since);
      query.until = String(range.until);
    }
    router.push(accountScopedRoute('report_panels_new', {}, query));
    return;
  }
  router.push(accountScopedRoute('report_panels_edit', { id: panelId.value }));
};

const exportPanel = async () => {
  if (
    exporting.value ||
    running.value ||
    runError.value ||
    !canExportPanel.value
  )
    return;
  exporting.value = true;
  exportError.value = false;
  downloaded.value = false;
  try {
    const { data } = await SavedReportPanelsAPI.export(
      panelId.value,
      runParams()
    );
    const fileName = generateFileName({
      type: `panel-${panel.value?.name || panelId.value}`,
      to: runResult.value?.until || Math.floor(Date.now() / 1000),
      accountName: currentAccount.value?.name,
      format: 'xlsx',
    });
    const url = URL.createObjectURL(
      new Blob([data], {
        type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      })
    );
    const link = document.createElement('a');
    link.href = url;
    link.download = fileName;
    link.click();
    URL.revokeObjectURL(url);
    downloaded.value = true;
  } catch {
    exportError.value = true;
    useAlert(t('REPORT_PANELS.ERRORS.EXPORT'));
  } finally {
    exporting.value = false;
  }
};

const backToList = () => {
  router.push(accountScopedRoute('report_panels_index'));
};

watch(
  () => [
    route.params.id,
    route.params.template,
    route.query.stage,
    route.query.amount,
    route.query.since,
    route.query.until,
  ],
  load,
  { immediate: true }
);
</script>

<template>
  <BlockPanelEditor
    v-if="!loading && !loadError && hasBlockWidgets"
    initial-reader
  />
  <div v-else-if="loading" class="flex justify-center py-16">
    <Spinner />
  </div>
  <div
    v-else-if="loadError"
    role="alert"
    class="grid gap-3 py-8 text-n-ruby-11"
  >
    <p>
      {{
        t(
          permissionDenied
            ? 'REPORT_PANELS.V2.FORBIDDEN'
            : 'REPORT_PANELS.ERRORS.LOAD'
        )
      }}
    </p>
    <Button
      :label="t('REPORT_PANELS.RETRY')"
      size="sm"
      class="justify-self-start"
      @click="load"
    />
    <Button
      :label="t('REPORT_PANELS.BACK')"
      size="sm"
      variant="ghost"
      class="justify-self-start"
      @click="backToList"
    />
  </div>
  <template v-else-if="panel">
    <PanelHeader
      :header-title="panel.name"
      :header-description="rangeDescription"
    >
      <div class="flex items-center gap-2 flex-wrap">
        <Button
          :label="t('REPORT_PANELS.BACK')"
          variant="ghost"
          size="sm"
          @click="backToList"
        />
        <Button
          v-if="canExportPanel"
          :label="t('REPORT_PANELS.EXPORT')"
          icon="i-ph-download-simple"
          size="sm"
          color="slate"
          :is-loading="exporting"
          :disabled="exporting || running || Boolean(runError)"
          data-testid="export-panel"
          @click="exportPanel"
        />
        <Button
          :label="
            t(
              isTemplate
                ? 'REPORT_PANELS.TEMPLATES.CUSTOMIZE'
                : 'REPORT_PANELS.EDIT'
            )
          "
          icon="i-lucide-pencil"
          size="sm"
          color="slate"
          :disabled="exporting"
          @click="editPanel"
        />
        <Button
          :label="t('REPORT_PANELS.REFRESH')"
          icon="i-lucide-refresh-cw"
          size="sm"
          :is-loading="running"
          :disabled="exporting || running"
          @click="runPanel"
        />
      </div>
    </PanelHeader>

    <p v-if="isTemplate" class="text-sm text-n-slate-11 mb-4">
      {{ t('REPORT_PANELS.TEMPLATES.LIVE_HINT') }}
    </p>
    <div v-if="canExportPanel" class="grid gap-2 text-sm text-n-slate-11 mb-4">
      <p>{{ t('REPORT_PANELS.EXPORT_STATUS.INCLUDES') }}</p>
      <p v-if="exporting" role="status" aria-live="polite">
        {{ t('REPORT_PANELS.EXPORT_STATUS.PENDING') }}
      </p>
      <div
        v-else-if="exportError"
        role="alert"
        class="text-n-ruby-11 flex flex-wrap items-center gap-2"
      >
        <span>{{ t('REPORT_PANELS.ERRORS.EXPORT') }}</span>
        <Button
          :label="t('REPORT_PANELS.RETRY')"
          variant="ghost"
          size="sm"
          data-testid="retry-export"
          @click="exportPanel"
        />
      </div>
      <p v-else-if="downloaded" role="status" aria-live="polite">
        {{ t('REPORT_PANELS.EXPORT_STATUS.DOWNLOADED') }}
      </p>
    </div>

    <div
      class="flex flex-col md:flex-row md:items-center gap-3 mt-4 mb-2 flex-wrap"
      :inert="exporting"
    >
      <span class="text-sm text-n-slate-11">
        {{ t('REPORT_PANELS.FIELDS.VIEW_RANGE') }}
      </span>
      <WootDatePicker
        v-model:date-range="viewDateRange"
        v-model:range-type="viewRangeType"
        :reference-date="panelReportingToday(panel?.reporting_timezone)"
        @date-range-changed="onViewDateChange"
      />
      <Button
        v-if="usingOverride || temporaryFields.length"
        :label="
          t(
            panel.schema_version === 2
              ? 'REPORT_PANELS.V2.RESET'
              : 'REPORT_PANELS.RESET_RANGE'
          )
        "
        data-testid="reset-overrides"
        size="sm"
        variant="ghost"
        @click="resetToSavedRange"
      />
    </div>
    <section
      v-if="panel.schema_version === 2"
      class="grid gap-3 rounded-xl border border-n-weak bg-n-solid-1 p-3 my-3 min-w-0"
    >
      <h2 class="text-sm font-medium text-n-slate-12">
        {{ t('REPORT_PANELS.V2.TEMPORARY') }}
      </h2>
      <PanelConditions
        :model-value="temporaryConditions"
        :timezone="panel.reporting_timezone"
        temporary
        @update:model-value="updateTemporary"
      />
      <div
        v-for="field in temporaryFields"
        :key="fieldIdentity(field)"
        class="flex flex-wrap items-center gap-2 text-sm text-n-slate-11"
      >
        <span
          >{{ temporaryFieldLabel(field) }}:
          {{
            field.operation === 'remove'
              ? t('REPORT_PANELS.V2.ALL')
              : temporaryFieldValues(field)
          }}</span
        >
        <Button
          :label="t('REPORT_PANELS.V2.RESET_FIELD')"
          intent="tertiary"
          size="sm"
          @click="resetField(field)"
        />
        <Button
          v-if="field.operation === 'set'"
          :label="t('REPORT_PANELS.V2.ALL')"
          intent="tertiary"
          size="sm"
          @click="
            updateTemporary(
              temporaryConditions.filter(
                item => fieldIdentity(item) !== fieldIdentity(field)
              )
            )
          "
        />
      </div>
    </section>
    <p v-else-if="!isTemplate" class="my-3 text-sm text-n-slate-11">
      {{ t('REPORT_PANELS.V2.LEGACY') }}
    </p>

    <PanelScopeSummary
      v-if="panel.schema_version !== 2"
      :panel="panel"
      :result="runResult"
      :attribute-labels="attributeLabels"
    />

    <div
      class="grid gap-4 grid-cols-1 md:grid-cols-2 xl:grid-cols-4 mt-4 min-w-0 max-w-full"
    >
      <PanelWidgetCard
        v-for="widget in panel.widgets"
        :key="widget.id"
        :widget="widget"
        :result="resultByWidgetId[widget.id]"
        :reporting-timezone="panel.reporting_timezone"
        :loading="running || retryingIds.has(widget.id)"
        :error="runError"
        :attribute-labels="attributeLabels"
        :attribute-types="attributeTypes"
        :class="widgetSizeClass(widget)"
        @retry="retryWidget(widget)"
      />
    </div>
  </template>
</template>
