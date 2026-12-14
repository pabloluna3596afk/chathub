<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  useTemplateRef,
  watch,
} from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useMapGetter } from 'dashboard/composables/store.js';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import InlineInput from 'dashboard/components-next/inline-input/InlineInput.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import draggable from 'vuedraggable';
import PanelWidgetCard from './components/PanelWidgetCard.vue';
import PanelScopeSummary from './components/PanelScopeSummary.vue';
import { buildPanelTemplate } from './panelTemplates';
import { validateSingleFilter } from 'dashboard/helper/validations';
import ConditionRow from 'dashboard/components-next/filter/ConditionRow.vue';
import { useConversationFilterContext } from 'dashboard/components-next/filter/provider';
import { useOperators } from 'dashboard/components-next/filter/operators';
import { buildAttributesFilterTypes } from 'dashboard/components-next/filter/helper/filterHelper';
import filterQueryGenerator from 'dashboard/helper/filterQueryGenerator';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import {
  DATE_PRESETS,
  METRIC_OPTIONS,
  METRIC_SOURCES,
  AGGREGATION_OPS,
  AGGREGATION_ENTITIES,
  TABLE_KINDS,
  CONTACT_ATTR_PREFIX,
  CONTACT_FILTER_PREFIX,
  MULTI_SELECT_SYSTEM_KEYS,
  SUMMABLE_CUSTOM_TYPES,
  defaultPivotConfig,
  cleanTableOptions,
  defaultColumnsForTableKind,
  defaultChartWidget,
  defaultMetricWidget,
  defaultTableWidget,
  emptyPanel,
  panelRangeToPickerDates,
  panelRangeToDates,
  panelPickerRangeToUnix,
  resolveTableColumns,
  normalizeAttrDisplayType,
  customAttributeColumnKey,
  DATE_AXIS_ATTR_TYPES,
  CA_COLUMN_PREFIX,
  EDITOR_TABS,
  WIDGET_SIZES,
  widgetSize,
  widgetCanvasClass,
  PANEL_TYPES,
  CHART_GROUPS,
  PREVIEW_DEBOUNCE_MS,
  panelTimezoneOffset,
  newWidgetId,
} from './panelConstants';
import PanelTablePivotBuilder from './components/PanelTablePivotBuilder.vue';
import PanelWidgetScope from './components/PanelWidgetScope.vue';
import PanelConditions from './components/PanelConditions.vue';
import PanelConversionReview from './components/PanelConversionReview.vue';
import {
  canonicalPanelFilters,
  panelDateBasis,
  serializePanelWidget,
} from './panelDefinition';
import subDays from 'date-fns/subDays';
import { format, isValid, parseISO } from 'date-fns';

const props = defineProps({
  isNew: { type: Boolean, default: false },
});

const { t, locale } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { accountScopedRoute, currentAccount } = useAccount();
const panelTimezone = ref(null);
const reportingTimezone = computed(
  () => panelTimezone.value || currentAccount.value.reporting_timezone || 'UTC'
);
const { filterTypes } = useConversationFilterContext();
const contactAttributes = useMapGetter('attributes/getContactAttributes');
const conversationAttributes = useMapGetter(
  'attributes/getConversationAttributes'
);
const labels = useMapGetter('labels/getLabels');
const { getOperatorTypes, presenceOperators } = useOperators();

const saving = ref(false);
const deleting = ref(false);
const deleteDialog = ref(null);
const conversionDialog = ref(null);
const originalDefinition = ref(null);
const capabilities = ref(null);
const legacy = ref(false);
const form = ref({ ...emptyPanel(), widgets: [defaultMetricWidget()] });
const tab = ref('content');
const editorRef = useTemplateRef('editorRef');
const validationError = ref(null);
const selectedId = ref(form.value.widgets[0].id);
const selectedWidget = computed(() =>
  form.value.widgets.find(widget => widget.id === selectedId.value)
);
const selectedIndex = computed(() =>
  form.value.widgets.findIndex(widget => widget.id === selectedId.value)
);
watch(
  () => [
    selectedWidget.value?.metric,
    selectedWidget.value?.source,
    selectedWidget.value?.aggregation_entity,
  ],
  (_values, previous) => {
    const widget = selectedWidget.value;
    if (!widget || legacy.value) return;
    const previousDefault = previous
      ? panelDateBasis({
          metric: previous[0],
          source: previous[1],
          aggregation_entity: previous[2],
        })
      : null;
    const bases =
      widget.source === 'aggregation'
        ? [panelDateBasis(widget), 'attribute']
        : [
            ...(capabilities.value?.metrics?.[widget.metric]?.date_bases || [
              panelDateBasis(widget),
            ]),
          ];
    if (capabilities.value?.metrics?.[widget.metric]?.custom_date_axis)
      bases.push('attribute');
    if (
      widget.date_basis === previousDefault ||
      !bases.includes(widget.date_basis)
    )
      widget.date_basis = panelDateBasis(widget);
  }
);
const typeIcon = type => PANEL_TYPES.find(item => item.value === type)?.icon;
const canvasClass = widgetCanvasClass;
const tileHeightClass = widget =>
  ({ metric: 'min-h-24', chart: 'min-h-36', table: 'min-h-44' })[widget.type] ||
  'min-h-36';
const ready = ref(false);
const loading = ref(true);
const loadFailed = ref(false);
const ownDrafts = new Map();
const expectedUpdatedAt = ref(null);
const expectedLockVersion = ref(null);
const updateScope = changes => {
  const widget = selectedWidget.value;
  if (changes.filter_scope === 'panel') {
    ownDrafts.set(widget.id, {
      filters: widget.filters || [],
      date_preset: widget.date_preset,
      custom_since: widget.custom_since,
      custom_until: widget.custom_until,
    });
  }
  if (changes.filter_scope === 'custom') {
    Object.assign(
      widget,
      ownDrafts.get(widget.id) || {
        filters: [],
        date_preset: form.value.date_preset,
      }
    );
  }
  Object.assign(widget, changes);
};
const preview = ref(null);
const previewPanel = ref(null);
const previewWidgets = ref([]);
const selectedPreviewWidget = computed(() =>
  previewWidgets.value.find(widget => widget.id === selectedId.value)
);
const previewRunning = ref(false);
const previewError = ref(false);
const previewRequest = useAbortableRequest();
let previewVersion = 0;
const groupOptions = computed(() =>
  CHART_GROUPS.map(value => ({
    value,
    label: t(`REPORT_PANELS.EDITOR.GROUPS.${value.toUpperCase()}`),
  }))
);
const attributeLabels = computed(() =>
  Object.fromEntries([
    ...(conversationAttributes.value || []).flatMap(attr => {
      const key = attr.attributeKey || attr.attribute_key;
      const label = attr.attributeDisplayName || attr.attribute_display_name;
      return [
        [key, label],
        [`ca:${key}`, label],
      ];
    }),
    ...(contactAttributes.value || []).flatMap(attr => {
      const key = attr.attributeKey || attr.attribute_key;
      const label = attr.attributeDisplayName || attr.attribute_display_name;
      return [
        [key, label],
        [`contact_ca:${key}`, label],
      ];
    }),
  ])
);
const widgetOptions = computed(() =>
  form.value.widgets.map((widget, index) => {
    let measure;
    if (widget.type === 'table') {
      if (widget.table_kind === 'pivot') {
        const row = widget.pivot.row_attribute;
        measure =
          attributeLabels.value[row] ||
          t(`REPORT_PANELS.DYNAMIC.ROWS_${row.toUpperCase()}`);
      } else {
        measure = t(
          TABLE_KINDS.find(kind => kind.value === widget.table_kind).labelKey
        );
      }
    } else if (widget.source === 'aggregation') {
      measure =
        attributeLabels.value[widget.aggregation_field] ||
        t('REPORT_PANELS.AGGREGATIONS.ALL_ROWS');
    } else {
      measure = t(`REPORT_PANELS.METRICS.${widget.metric}`);
    }
    const type = t(`REPORT_PANELS.EDITOR.TYPES.${widget.type.toUpperCase()}`);
    return {
      value: widget.id,
      short: widget.title || measure,
      label: `${index + 1}. ${type}: ${widget.title || measure}`,
    };
  })
);
const widgetLabel = widget =>
  widgetOptions.value.find(option => option.value === widget.id)?.short || '';
const attributeTypes = computed(() =>
  Object.fromEntries([
    ...(conversationAttributes.value || []).flatMap(attr => {
      const key = attr.attributeKey || attr.attribute_key;
      const type = normalizeAttrDisplayType(attr);
      return [
        [key, type],
        [`ca:${key}`, type],
      ];
    }),
    ...(contactAttributes.value || []).flatMap(attr => {
      const key = attr.attributeKey || attr.attribute_key;
      const type = normalizeAttrDisplayType(attr);
      return [
        [key, type],
        [`contact_ca:${key}`, type],
      ];
    }),
  ])
);
const resultById = computed(() =>
  Object.fromEntries(
    (preview.value?.widgets || []).map(result => [result.id, result])
  )
);
const uiFilters = ref([]);
const conditionsRef = useTemplateRef('conditionsRef');
const customDateRange = ref([subDays(new Date(), 6), new Date()]);
const customDateValues = computed(() =>
  customDateRange.value.map(date =>
    isValid(date) ? format(date, 'yyyy-MM-dd') : ''
  )
);

const pageTitle = computed(() =>
  props.isNew ? t('REPORT_PANELS.CREATE') : t('REPORT_PANELS.EDIT')
);
const isEditingName = ref(false);
const nameInput = ref(null);
const nameEditButton = ref(null);
const previousName = ref('');
const editorTabs = computed(() =>
  EDITOR_TABS.map(item => ({
    id: `tab-${item.toLowerCase()}`,
    label: t(`REPORT_PANELS.EDITOR.TABS.${item}`),
    value: item.toLowerCase(),
  }))
);
const startEditingName = async () => {
  previousName.value = form.value.name;
  isEditingName.value = true;
  await nextTick();
  nameInput.value.focus();
};
const finishEditingName = async (cancel = false) => {
  if (!isEditingName.value) return;
  if (cancel) form.value.name = previousName.value;
  isEditingName.value = false;
  await nextTick();
  nameEditButton.value?.$el.focus();
};

const isCustomRange = computed(() => form.value.date_preset === 'custom');

const datePresetOptions = computed(() =>
  DATE_PRESETS.map(preset => ({
    value: preset.value,
    label: t(preset.labelKey),
  }))
);

const dateAttributeOptions = computed(() => {
  const created = {
    value: '',
    label: t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE_CREATED_AT'),
  };
  const attrs = (conversationAttributes.value || [])
    .filter(attr => DATE_AXIS_ATTR_TYPES.has(normalizeAttrDisplayType(attr)))
    .map(attr => {
      const key = attr.attributeKey || attr.attribute_key;
      return {
        value: `${CA_COLUMN_PREFIX}${key}`,
        label: attr.attributeDisplayName || attr.attribute_display_name || key,
      };
    });
  return [created, ...attrs];
});

const scopeRange = computed(() => {
  const dates = panelRangeToDates({
    ...form.value,
    reporting_timezone: reportingTimezone.value,
  });
  const formatter = new Intl.DateTimeFormat(locale.value, {
    dateStyle: 'medium',
    timeZone: reportingTimezone.value,
  });
  return dates.map(date => formatter.format(date)).join(' – ');
});
const metricOptions = computed(() =>
  METRIC_OPTIONS.filter(
    metric =>
      legacy.value ||
      !capabilities.value ||
      capabilities.value.metrics[metric]?.visualizations.includes(
        selectedWidget.value?.type || 'metric'
      )
  ).map(metric => ({
    value: metric,
    label: t(`REPORT_PANELS.METRICS.${metric}`),
  }))
);

const metricSourceOptions = computed(() =>
  METRIC_SOURCES.map(item => ({
    value: item.value,
    label: t(item.labelKey),
  }))
);

const aggregationOpOptions = computed(() =>
  AGGREGATION_OPS.map(item => ({
    value: item.value,
    label: t(item.labelKey),
  }))
);

const aggregationEntityOptions = computed(() =>
  AGGREGATION_ENTITIES.map(item => ({
    value: item.value,
    label: t(item.labelKey),
  }))
);

const tableKindOptions = computed(() =>
  TABLE_KINDS.map(kind => ({
    value: kind.value,
    label: t(kind.labelKey),
  }))
);

const syncCustomDates = () => {
  if (!customDateRange.value.every(date => isValid(date))) {
    form.value.custom_since = null;
    form.value.custom_until = null;
    return;
  }
  [form.value.custom_since, form.value.custom_until] = panelPickerRangeToUnix(
    customDateRange.value,
    reportingTimezone.value
  );
};

const onPresetChange = () => {
  if (!isCustomRange.value) {
    form.value.custom_since = null;
    form.value.custom_until = null;
    return;
  }
  const [from, to] = panelRangeToPickerDates({
    date_preset: 'last_7_days',
    reporting_timezone: reportingTimezone.value,
  });
  customDateRange.value = [from, to];
  syncCustomDates();
};

const onCustomDateChange = (index, value) => {
  customDateRange.value[index] = parseISO(value);
  syncCustomDates();
};

// Group system / conversation custom / contact filters for the builder.
const panelFilterTypes = computed(() => {
  const types = filterTypes.value || [];
  const system = types
    .filter(item => item.attributeModel !== 'customAttributes')
    .map(item => {
      let next = { ...item };
      if (MULTI_SELECT_SYSTEM_KEYS.has(item.attributeKey)) {
        next = { ...next, inputType: 'multiSelect' };
      }
      if (item.attributeKey === 'labels') {
        next = {
          ...next,
          attributeName: t('REPORT_PANELS.FILTERS.CONVERSATION_LABELS'),
          label: t('REPORT_PANELS.FILTERS.CONVERSATION_LABELS'),
        };
      }
      return next;
    });
  const conversationCustom = types.filter(
    item => item.attributeModel === 'customAttributes'
  );
  const contactLabelsKey = `${CONTACT_FILTER_PREFIX}labels`;
  const contactLabels = {
    attributeKey: contactLabelsKey,
    value: contactLabelsKey,
    attributeName: t('REPORT_PANELS.FILTERS.CONTACT_LABELS'),
    label: t('REPORT_PANELS.FILTERS.CONTACT_LABELS'),
    inputType: 'multiSelect',
    options: (labels.value || []).map(label => ({
      id: label.title,
      name: label.title,
    })),
    dataType: 'text',
    filterOperators: presenceOperators.value,
    attributeModel: 'standard',
    customAttributeType: 'contact',
    sourceAttributeKey: 'labels',
  };
  const contactCustom = buildAttributesFilterTypes(
    contactAttributes.value || [],
    getOperatorTypes,
    'contact'
  ).map(item => {
    const keyed = `${CONTACT_ATTR_PREFIX}${item.attributeKey}`;
    return {
      ...item,
      attributeKey: keyed,
      value: keyed,
      sourceAttributeKey: item.attributeKey,
      customAttributeType: 'contact_attribute',
    };
  });

  const grouped = [];
  if (system.length) {
    grouped.push({
      value: '__system_attrs__',
      label: t('REPORT_PANELS.FILTERS.SYSTEM_ATTRIBUTES'),
      disabled: true,
    });
    grouped.push(...system);
  }
  if (conversationCustom.length) {
    grouped.push({
      value: '__custom_attrs__',
      label: t('REPORT_PANELS.FILTERS.CUSTOM_ATTRIBUTES'),
      disabled: true,
    });
    grouped.push(...conversationCustom);
  }
  grouped.push({
    value: '__contact_attrs__',
    label: t('REPORT_PANELS.FILTERS.CONTACT_ATTRIBUTES'),
    disabled: true,
  });
  grouped.push(contactLabels);
  if (contactCustom.length) {
    grouped.push({
      value: '__contact_custom_attrs__',
      label: t('REPORT_PANELS.FILTERS.CONTACT_CUSTOM_ATTRIBUTES'),
      disabled: true,
    });
    grouped.push(...contactCustom);
  }
  return grouped.length ? grouped : types;
});

const resolveFilterType = attributeKey =>
  panelFilterTypes.value.find(
    item => item.attributeKey === attributeKey || item.value === attributeKey
  );

const hasMixedFilterGroups = computed(() => {
  if (uiFilters.value.length < 2) return false;
  let hasConversation = false;
  let hasContact = false;
  uiFilters.value.forEach(filter => {
    const type = resolveFilterType(filter.attributeKey);
    if (
      type?.customAttributeType === 'contact_attribute' ||
      type?.customAttributeType === 'contact'
    ) {
      hasContact = true;
    } else {
      hasConversation = true;
    }
  });
  return hasConversation && hasContact;
});

const contactFilterLookupKey = filter => {
  if (filter.custom_attribute_type === 'contact_attribute') {
    return `${CONTACT_ATTR_PREFIX}${filter.attribute_key}`;
  }
  if (filter.custom_attribute_type === 'contact') {
    return `${CONTACT_FILTER_PREFIX}${filter.attribute_key}`;
  }
  return filter.attribute_key;
};

const hydrateFilterValues = (filter, types) => {
  const lookupKey = contactFilterLookupKey(filter);
  const type = types.find(
    item => item.attributeKey === lookupKey || item.value === lookupKey
  );
  const values = filter.values;
  if (!Array.isArray(values)) return values ?? [];
  if (!type) return values;

  if (type.inputType === 'multiSelect') {
    return values.map(id => {
      const option = type.options?.find(
        opt => opt.id === id || String(opt.id) === String(id)
      );
      return option || { id, name: String(id) };
    });
  }

  if (
    ['searchSelect', 'asyncSearchSelect', 'booleanSelect'].includes(
      type.inputType
    )
  ) {
    const id = values[0];
    const option = type.options?.find(
      opt => opt.id === id || String(opt.id) === String(id)
    );
    return option || { id, name: String(id) };
  }

  return values[0] ?? '';
};

const ensureWidgetDefaults = widget => {
  if (!legacy.value) {
    widget.filter_scope ||= 'panel';
    widget.date_basis ||= panelDateBasis(widget);
  }
  if (widget.type === 'metric' || widget.type === 'chart') {
    if (!widget.source) widget.source = 'preset';
    if (!widget.aggregation_op) widget.aggregation_op = 'count';
    if (widget.aggregation_field == null) widget.aggregation_field = '';
    if (widget.aggregation_group_field == null) {
      widget.aggregation_group_field = '';
    }
    if (!widget.aggregation_entity) widget.aggregation_entity = 'conversations';
  }
  if (widget.type === 'table' && !widget.column_aggregations) {
    widget.column_aggregations = {};
  }
  return widget;
};

const loadExisting = async () => {
  if (props.isNew) {
    if (route.query.template) {
      const draft = buildPanelTemplate(route.query.template, t, {
        ...route.query,
        attributes: conversationAttributes.value || [],
      });
      if (!draft) throw new Error('Invalid panel template');
      form.value = {
        ...draft,
        widgets: draft.widgets.map(ensureWidgetDefaults),
      };
      selectedId.value = form.value.widgets[0].id;
      if (draft.date_preset === 'custom') {
        customDateRange.value = panelRangeToPickerDates({
          ...draft,
          reporting_timezone: reportingTimezone.value,
        });
      }
    }
    return;
  }
  try {
    const { data } = await SavedReportPanelsAPI.show(route.params.id);
    legacy.value = data.schema_version !== 2;
    expectedUpdatedAt.value = data.updated_at;
    expectedLockVersion.value = data.lock_version;
    originalDefinition.value = JSON.parse(JSON.stringify(data));
    panelTimezone.value = data.reporting_timezone;
    form.value = {
      name: data.name,
      description: data.description || '',
      date_preset: data.date_preset,
      custom_since: data.custom_since,
      custom_until: data.custom_until,
      date_attribute: data.date_attribute || '',
      business_hours: data.business_hours,
      favorite: data.favorite,
      filters: data.filters || [],
      widgets: (data.widgets || []).map(ensureWidgetDefaults),
      schema_version: data.schema_version,
      timezone: data.timezone || data.reporting_timezone,
    };
    selectedId.value = form.value.widgets[0]?.id;
    if (data.date_preset === 'custom') {
      customDateRange.value = panelRangeToPickerDates(data);
    }
    const types = panelFilterTypes.value || [];
    uiFilters.value = (data.filters || []).map(filter => ({
      attributeKey: contactFilterLookupKey(filter),
      filterOperator: filter.filter_operator,
      values: hydrateFilterValues(filter, types),
      queryOperator: filter.query_operator || 'and',
    }));
  } catch {
    loadFailed.value = true;
  }
};

const addFilter = () => {
  if (uiFilters.value.length >= 10) {
    useAlert(t('REPORT_PANELS.ERRORS.MAX_FILTERS'));
    return;
  }
  uiFilters.value.push({
    attributeKey: 'status',
    filterOperator: 'equal_to',
    values: [],
    queryOperator: 'and',
  });
};

const removeFilter = index => {
  uiFilters.value.splice(index, 1);
};

const addWidget = type => {
  if (form.value.widgets.length >= 12) {
    useAlert(t('REPORT_PANELS.ERRORS.MAX_WIDGETS'));
    return;
  }
  if (type === 'metric') form.value.widgets.push(defaultMetricWidget());
  else if (type === 'chart') form.value.widgets.push(defaultChartWidget());
  else form.value.widgets.push(defaultTableWidget());
  selectedId.value = form.value.widgets.at(-1).id;
  ensureWidgetDefaults(form.value.widgets.at(-1));
  tab.value = 'content';
};

const removeWidget = index => {
  form.value.widgets.splice(index, 1);
  selectedId.value =
    form.value.widgets[Math.min(index, form.value.widgets.length - 1)]?.id;
};
const duplicateWidget = widget => {
  const copy = JSON.parse(JSON.stringify(widget));
  copy.id = newWidgetId();
  form.value.widgets.push(copy);
  selectedId.value = copy.id;
};

const changeWidgetType = type => {
  const widget = selectedWidget.value;
  if (widget.type === type) return;
  const widgetFactories = {
    metric: defaultMetricWidget,
    chart: defaultChartWidget,
    table: defaultTableWidget,
  };
  const defaults = widgetFactories[type]();
  form.value.widgets[selectedIndex.value] = {
    ...defaults,
    ...(type !== 'table' && widget.type !== 'table' ? widget : {}),
    type,
    id: widget.id,
    title: widget.title,
    size: widget.size,
    filter_scope: widget.filter_scope,
    filters: widget.filters,
    date_preset: widget.date_preset,
    custom_since: widget.custom_since,
    custom_until: widget.custom_until,
    date_basis: widget.date_basis,
    date_attribute: widget.date_attribute,
  };
};

const onMetricSourceChange = widget => {
  if (widget.source === 'aggregation') {
    widget.aggregation_op = widget.aggregation_op || 'count';
    widget.aggregation_entity = widget.aggregation_entity || 'conversations';
    widget.aggregation_field = widget.aggregation_field || '';
    widget.aggregation_group_field = widget.aggregation_group_field || '';
  } else {
    widget.metric = widget.metric || 'conversations_count';
  }
};

const aggregationFieldOptions = widget => {
  const entity = widget.aggregation_entity || 'conversations';
  const attrs =
    entity === 'contacts'
      ? contactAttributes.value || []
      : conversationAttributes.value || [];
  const op = widget.aggregation_op || 'count';
  // Count can target any attribute (non-empty presence). Sum/avg/min/max need numeric.
  const filtered =
    op === 'count'
      ? attrs
      : attrs.filter(attr =>
          SUMMABLE_CUSTOM_TYPES.has(normalizeAttrDisplayType(attr))
        );
  return filtered.map(attr => {
    const key = attr.attributeKey || attr.attribute_key;
    return {
      value: customAttributeColumnKey(key),
      label: attr.attributeDisplayName || attr.attribute_display_name || key,
    };
  });
};

const aggregationMeasureOptions = widget => {
  const options = aggregationFieldOptions(widget);
  if (widget.aggregation_op !== 'count') return options;
  return [
    { value: '', label: t('REPORT_PANELS.AGGREGATIONS.ALL_ROWS') },
    ...options,
  ];
};

const selectedOperation = computed(() => {
  const widget = selectedWidget.value;
  if (widget.source === 'aggregation') return widget.aggregation_op;
  return widget.metric.startsWith('avg_') || widget.metric === 'reply_time'
    ? 'avg'
    : 'count';
});

const onAggregationOpChange = widget => {
  const field = widget.aggregation_field;
  if (!field) return;
  const allowed = new Set(
    aggregationFieldOptions(widget).map(item => item.value)
  );
  if (!allowed.has(field)) {
    widget.aggregation_field = '';
  }
};

const DATE_GROUP_ATTR_TYPES = new Set(['date', 'datetime']);

const aggregationGroupFieldOptions = widget => {
  const entity = widget.aggregation_entity || 'conversations';
  const attrs =
    entity === 'contacts'
      ? contactAttributes.value || []
      : conversationAttributes.value || [];
  return attrs
    .filter(attr => DATE_GROUP_ATTR_TYPES.has(normalizeAttrDisplayType(attr)))
    .map(attr => {
      const key = attr.attributeKey || attr.attribute_key;
      return {
        value: customAttributeColumnKey(key),
        label: attr.attributeDisplayName || attr.attribute_display_name || key,
      };
    });
};

const onTableKindChange = (widget, kind) => {
  widget.table_kind = kind;
  widget.columns = defaultColumnsForTableKind(kind);
  widget.column_aggregations = {};
  if (kind === 'pivot') widget.pivot = defaultPivotConfig();
  else delete widget.pivot;
  cleanTableOptions(widget);
};

const buildPayload = () => {
  let filters = [];
  if (uiFilters.value.length) {
    const generated = filterQueryGenerator(
      uiFilters.value.map(filter => {
        const type = resolveFilterType(filter.attributeKey);
        const isContactCustom =
          type?.customAttributeType === 'contact_attribute';
        const isContactEntity = type?.customAttributeType === 'contact';
        const attributeKey =
          isContactCustom || isContactEntity
            ? type.sourceAttributeKey
            : filter.attributeKey.replace(
                new RegExp(`^${CONTACT_ATTR_PREFIX}|^${CONTACT_FILTER_PREFIX}`),
                ''
              );
        let customAttributeType = '';
        if (isContactCustom) customAttributeType = 'contact_attribute';
        else if (isContactEntity) customAttributeType = 'contact';
        return {
          attribute_key: attributeKey,
          filter_operator: filter.filterOperator,
          values: filter.values,
          query_operator: filter.queryOperator,
          custom_attribute_type: customAttributeType,
        };
      })
    );
    filters = generated.payload || [];
  }
  const widgets = form.value.widgets.map(widget => {
    const next = { ...ensureWidgetDefaults({ ...widget }) };
    if (next.type === 'table') {
      next.columns = resolveTableColumns(next.table_kind, next.columns);
      const aggregations = next.column_aggregations || {};
      next.column_aggregations = Object.fromEntries(
        Object.entries(aggregations).filter(
          ([key, op]) => next.columns.includes(key) && Boolean(op)
        )
      );
      cleanTableOptions(next);
    }
    return next;
  });
  const definition = { ...form.value };
  if (legacy.value) {
    delete definition.schema_version;
    delete definition.timezone;
  }
  return {
    saved_report_panel: {
      ...definition,
      ...(legacy.value
        ? {}
        : {
            schema_version: 2,
            timezone: reportingTimezone.value,
            date_attribute: '',
          }),
      widgets: legacy.value ? widgets : widgets.map(serializePanelWidget),
      filters: legacy.value
        ? filters
        : canonicalPanelFilters(
            form.value.filters || [],
            panelFilterTypes.value,
            reportingTimezone.value
          ),
    },
    ...(expectedUpdatedAt.value
      ? { expected_updated_at: expectedUpdatedAt.value }
      : {}),
    ...(expectedLockVersion.value != null
      ? { expected_lock_version: expectedLockVersion.value }
      : {}),
  };
};

const configurationValid = computed(
  () =>
    form.value.widgets.length > 0 &&
    form.value.widgets.every(
      widget =>
        widget.source !== 'aggregation' ||
        widget.aggregation_op === 'count' ||
        Boolean(widget.aggregation_field)
    ) &&
    (legacy.value
      ? uiFilters.value.every(
          filter =>
            !validateSingleFilter({
              attribute_key: filter.attributeKey,
              filter_operator: filter.filterOperator,
              values: filter.values,
            })
        )
      : form.value.filters.every(filter => !validateSingleFilter(filter))) &&
    (!isCustomRange.value ||
      (form.value.custom_since &&
        form.value.custom_until &&
        form.value.custom_since <= form.value.custom_until))
);

const runPreview = async (payload, version) => {
  try {
    const response = await previewRequest.run(signal =>
      SavedReportPanelsAPI.preview(
        {
          ...payload,
          timezone_offset: panelTimezoneOffset(reportingTimezone.value),
        },
        { signal }
      )
    );
    if (!response || version !== previewVersion) return;
    preview.value = response.data;
    previewPanel.value = {
      ...payload.saved_report_panel,
      reporting_timezone: reportingTimezone.value,
    };
    previewWidgets.value = payload.saved_report_panel.widgets;
  } catch (error) {
    if (version === previewVersion) {
      previewError.value = true;
      const field = error.response?.data?.errors?.find(item =>
        item.path.startsWith('widgets.')
      );
      if (field) {
        const index = Number(field.path.split('.')[1]);
        selectedId.value = form.value.widgets[index]?.id;
        validationError.value = {
          message: t('REPORT_PANELS.V2.CONFIG_ERROR'),
          tab: 'content',
        };
      }
    }
  } finally {
    if (version === previewVersion) previewRunning.value = false;
  }
};

watch(
  () => [ready.value, configurationValid.value, JSON.stringify(buildPayload())],
  ([isReady, valid, payload], _previous, onCleanup) => {
    previewVersion += 1;
    const version = previewVersion;
    preview.value = null;
    previewError.value = false;
    previewRunning.value = isReady && valid;
    if (!isReady || !valid) return;
    const timer = setTimeout(
      () => runPreview(JSON.parse(payload), version),
      PREVIEW_DEBOUNCE_MS
    );
    onCleanup(() => {
      clearTimeout(timer);
      previewRequest.abort();
    });
  },
  { immediate: true }
);

onBeforeUnmount(() => {
  previewVersion += 1;
});

const showValidationError = async (message, targetTab, selector) => {
  validationError.value = { message, tab: targetTab };
  if (targetTab !== 'name') tab.value = targetTab;
  else isEditingName.value = true;
  await nextTick();
  editorRef.value.querySelector(selector)?.focus();
};

const save = async () => {
  if (saving.value || deleting.value) return;
  validationError.value = null;
  if (!form.value.name.trim()) {
    await showValidationError(
      t('REPORT_PANELS.ERRORS.NAME_REQUIRED'),
      'name',
      '#panel-name'
    );
    return;
  }
  if (!form.value.widgets.length) {
    await showValidationError(
      t('REPORT_PANELS.ERRORS.WIDGET_REQUIRED'),
      'content',
      '[data-testid="add-content"]'
    );
    return;
  }
  if (form.value.date_preset === 'custom') {
    syncCustomDates();
    if (
      !form.value.custom_since ||
      !form.value.custom_until ||
      form.value.custom_since > form.value.custom_until
    ) {
      await showValidationError(
        t('REPORT_PANELS.ERRORS.CUSTOM_RANGE_REQUIRED'),
        'filters',
        '[data-testid="custom-date-0"] input'
      );
      return;
    }
  }
  if (legacy.value && uiFilters.value.length) {
    const rows = [].concat(conditionsRef.value || []);
    const valid =
      rows.length === uiFilters.value.length &&
      rows.every(row => row.validate());
    if (!valid) {
      await showValidationError(
        t('REPORT_PANELS.ERRORS.FILTERS_INVALID'),
        'filters',
        '[data-testid="filters-step"] button'
      );
      return;
    }
  }
  if (!configurationValid.value) {
    selectedId.value = form.value.widgets.find(
      widget =>
        widget.source === 'aggregation' &&
        widget.aggregation_op !== 'count' &&
        !widget.aggregation_field
    )?.id;
    await showValidationError(
      t('REPORT_PANELS.EDITOR.MEASURE_REQUIRED'),
      'content',
      '[data-testid="aggregation-field"] button'
    );
    return;
  }
  saving.value = true;
  try {
    const payload = legacy.value
      ? {
          saved_report_panel: {
            name: form.value.name,
            description: form.value.description,
            favorite: form.value.favorite,
          },
        }
      : buildPayload();
    if (props.isNew) {
      const { data } = await SavedReportPanelsAPI.create(payload);
      router.replace(accountScopedRoute('report_panels_show', { id: data.id }));
    } else {
      await SavedReportPanelsAPI.update(route.params.id, payload);
      router.push(
        accountScopedRoute('report_panels_show', { id: route.params.id })
      );
    }
  } catch (error) {
    const field = error.response?.data?.errors?.[0];
    if (error.response?.status === 409) {
      useAlert(t('REPORT_PANELS.V2.CONFLICT'));
      return;
    }
    if (field) {
      if (field.path.startsWith('widgets.'))
        selectedId.value =
          form.value.widgets[Number(field.path.split('.')[1])]?.id;
      await showValidationError(
        t('REPORT_PANELS.V2.CONFIG_ERROR'),
        field.path.startsWith('filters') ? 'filters' : 'content',
        'input, button'
      );
    }
    useAlert(t('REPORT_PANELS.ERRORS.SAVE'));
  } finally {
    saving.value = false;
  }
};

const destroyPanel = async () => {
  if (props.isNew || deleting.value || saving.value) return;
  deleting.value = true;
  try {
    await SavedReportPanelsAPI.delete(route.params.id);
    deleteDialog.value.close();
    router.push(accountScopedRoute('report_panels_index'));
  } catch {
    useAlert(t('REPORT_PANELS.ERRORS.SAVE'));
  } finally {
    deleting.value = false;
  }
};

const acceptConversion = result => {
  form.value = result.definition;
  legacy.value = false;
  expectedLockVersion.value = result.lock_version;
  selectedId.value = form.value.widgets[0]?.id;
};

const cancelEdit = () => {
  if (saving.value || deleting.value) return;
  if (props.isNew) {
    router.push(accountScopedRoute('report_panels_index'));
    return;
  }
  router.push(
    accountScopedRoute('report_panels_show', { id: route.params.id })
  );
};

onMounted(async () => {
  try {
    const response = await SavedReportPanelsAPI.capabilities();
    capabilities.value = response.data;
    await Promise.all([
      store.dispatch('attributes/get'),
      store.dispatch('agents/get'),
      store.dispatch('inboxes/get'),
      store.dispatch('teams/get'),
      store.dispatch('labels/get'),
      store.dispatch('campaigns/get'),
    ]);
    await loadExisting();
    if (!legacy.value)
      form.value.widgets = form.value.widgets.map(ensureWidgetDefaults);
    ready.value = !loadFailed.value;
  } catch {
    loadFailed.value = true;
  } finally {
    loading.value = false;
  }
});
</script>

<template>
  <div
    ref="editorRef"
    class="w-full min-w-0 max-w-[96rem] mx-auto flex flex-col gap-3 pt-6 pb-8"
  >
    <header
      class="flex shrink-0 flex-wrap items-center justify-between gap-3 pb-2 border-b border-n-weak"
      data-testid="panel-topbar"
    >
      <div class="flex flex-1 items-center min-w-0 gap-2">
        <Button
          icon="i-lucide-arrow-left"
          intent="tertiary"
          size="sm"
          :aria-label="t('REPORT_PANELS.BACK')"
          :disabled="saving || deleting"
          @click="cancelEdit"
        />
        <div
          class="flex min-w-0 items-center gap-1"
          :class="{ 'flex-1': isEditingName }"
        >
          <InlineInput
            v-show="isEditingName"
            id="panel-name"
            ref="nameInput"
            v-model="form.name"
            :label="t('REPORT_PANELS.FIELDS.NAME')"
            :placeholder="t('REPORT_PANELS.FIELDS.NAME_PLACEHOLDER')"
            custom-label-class="sr-only"
            custom-input-class="!text-sm !font-normal !w-full focus-visible:!outline focus-visible:!outline-1 focus-visible:!outline-n-brand"
            class="min-w-0 w-full"
            :aria-invalid="validationError?.tab === 'name' && !form.name.trim()"
            :aria-describedby="
              validationError?.tab === 'name' && !form.name.trim()
                ? 'panel-name-error'
                : undefined
            "
            data-testid="panel-name"
            @enter-press="finishEditingName()"
            @escape-press="finishEditingName(true)"
            @blur="isEditingName = false"
          />
          <h1
            v-if="!isEditingName"
            class="m-0 truncate text-sm font-normal text-n-slate-12"
            :title="form.name || pageTitle"
          >
            {{ form.name || pageTitle }}
          </h1>
          <Button
            v-if="!isEditingName"
            ref="nameEditButton"
            icon="i-lucide-pencil"
            intent="tertiary"
            size="sm"
            class="shrink-0"
            :aria-label="t('REPORT_PANELS.EDITOR.EDIT_NAME')"
            data-testid="edit-panel-name"
            @click="startEditingName"
          />
        </div>
      </div>
      <div class="flex flex-wrap items-center gap-2 min-w-0">
        <Button
          v-if="!isNew"
          :label="t('REPORT_PANELS.DELETE')"
          intent="destructive"
          variant="ghost"
          color="ruby"
          size="sm"
          :disabled="saving || deleting"
          data-testid="delete-panel"
          @click="deleteDialog.open()"
        />
        <Button
          icon="i-lucide-star"
          intent="tertiary"
          size="sm"
          :class="{ 'bg-n-alpha-2': form.favorite }"
          :aria-label="t('REPORT_PANELS.FIELDS.FAVORITE')"
          :aria-pressed="form.favorite"
          data-testid="panel-favorite"
          :disabled="!ready || saving || deleting"
          @click="form.favorite = !form.favorite"
        />
        <Button
          :label="
            t(isNew ? 'REPORT_PANELS.SAVE' : 'REPORT_PANELS.EDITOR.UPDATE')
          "
          intent="primary"
          :is-loading="saving"
          :disabled="!ready || saving || deleting"
          data-testid="save-panel"
          @click="save"
        />
      </div>
    </header>
    <p
      v-if="validationError?.tab === 'name' && !form.name.trim()"
      id="panel-name-error"
      role="alert"
      class="m-0 text-sm text-n-ruby-11"
    >
      {{ validationError.message }}
    </p>
    <Spinner v-if="loading" class="self-center" />
    <p v-else-if="loadFailed" role="alert" class="text-sm text-n-ruby-11">
      {{ t('REPORT_PANELS.ERRORS.LOAD') }}
    </p>
    <template v-else>
      <section
        v-if="legacy"
        class="grid gap-2 mb-3 rounded-xl border border-n-weak bg-n-solid-1 p-3"
      >
        <p class="text-sm text-n-slate-11">
          {{ t('REPORT_PANELS.V2.LEGACY') }}
        </p>
        <Button
          :label="t('REPORT_PANELS.V2.REVIEW')"
          intent="secondary"
          icon="i-lucide-list-checks"
          class="justify-self-start"
          @click="conversionDialog.open()"
        />
      </section>
      <div class="min-w-0 max-w-full overflow-x-auto pb-1">
        <TabBar
          :tabs="editorTabs"
          :initial-active-tab="editorTabs.findIndex(item => item.value === tab)"
          :tab-list-label="t('REPORT_PANELS.EDITOR.STEPS_LABEL')"
          class="[&_button]:!text-n-slate-12"
          @tab-changed="tab = $event.value"
        />
      </div>

      <section
        v-show="tab === 'content'"
        class="grid grid-cols-1 min-[1200px]:grid-cols-[16rem_minmax(0,1fr)_22rem] gap-3 min-w-0 items-stretch"
        data-testid="content-tab"
        :inert="legacy"
      >
        <aside
          class="min-w-0 grid content-start gap-3 rounded-xl border border-n-weak bg-n-solid-1 p-3"
          data-testid="content-picker"
        >
          <h2
            class="m-0 text-xs font-semibold tracking-wider uppercase text-n-slate-11"
          >
            {{ t('REPORT_PANELS.EDITOR.ELEMENTS') }}
          </h2>
          <draggable
            v-model="form.widgets"
            item-key="id"
            tag="ul"
            handle=".drag-handle"
            ghost-class="opacity-40"
            class="grid gap-1 list-none p-0 m-0"
          >
            <template #item="{ element }">
              <li
                class="group/element flex items-center gap-0 rounded-md px-1 min-w-0 text-n-slate-12"
                :class="
                  selectedId === element.id
                    ? 'bg-n-alpha-2 font-medium'
                    : 'hover:bg-n-alpha-2'
                "
              >
                <span
                  v-tooltip="t('REPORT_PANELS.EDITOR.DRAG')"
                  class="drag-handle cursor-grab p-1 text-n-slate-11"
                  role="img"
                  :aria-label="t('REPORT_PANELS.EDITOR.DRAG')"
                >
                  <Icon icon="i-lucide-grip-vertical" class="size-4" />
                </span>
                <button
                  type="button"
                  class="flex-1 min-w-0 min-h-8 flex items-center gap-1 py-1 pe-1 text-sm text-start focus-visible:ring-2 focus-visible:ring-n-brand rounded-md"
                  :aria-pressed="selectedId === element.id"
                  :data-testid="`element-${element.id}`"
                  @click="selectedId = element.id"
                >
                  <Icon
                    :icon="typeIcon(element.type)"
                    class="size-4 shrink-0"
                  />
                  <span
                    class="truncate flex-1 min-w-0"
                    :title="widgetLabel(element)"
                    >{{ widgetLabel(element) }}</span
                  >
                  <Icon
                    icon="i-lucide-chevron-right"
                    class="size-4 shrink-0 text-n-slate-11"
                    aria-hidden="true"
                  />
                </button>
                <div
                  class="flex w-8 shrink-0 items-center [@media(hover:hover)_and_(pointer:fine)]:opacity-0 group-hover/element:!opacity-100 group-focus-within/element:!opacity-100"
                >
                  <Button
                    :aria-label="t('REPORT_PANELS.V2.DUPLICATE')"
                    :title="t('REPORT_PANELS.V2.DUPLICATE')"
                    icon="i-lucide-copy"
                    intent="tertiary"
                    size="xs"
                    :disabled="form.widgets.length >= 12"
                    @click="duplicateWidget(element)"
                  />
                </div>
              </li>
            </template>
          </draggable>
          <Button
            :label="t('REPORT_PANELS.EDITOR.ADD')"
            icon="i-lucide-plus"
            intent="tertiary"
            size="sm"
            class="mt-2 w-full !h-8 !outline-none !border border-dashed !border-n-weak !rounded-lg"
            :disabled="form.widgets.length >= 12"
            data-testid="add-content"
            @click="addWidget('metric')"
          />
        </aside>

        <div
          class="min-w-0 w-full rounded-xl border border-n-weak bg-n-solid-1 p-3 grid gap-3 content-start"
          :aria-label="t('REPORT_PANELS.EDITOR.SELECTED_PREVIEW')"
          :aria-busy="previewRunning"
          data-testid="live-preview"
        >
          <div class="flex items-center gap-2">
            <h2
              class="m-0 text-xs font-semibold tracking-wider uppercase text-n-slate-11 flex-1"
            >
              {{ t('REPORT_PANELS.EDITOR.SELECTED_PREVIEW') }}
            </h2>
            <Button
              v-tooltip="t('REPORT_PANELS.EDITOR.PREVIEW_HINT')"
              icon="i-lucide-info"
              variant="ghost"
              color="slate"
              size="xs"
              :aria-label="t('REPORT_PANELS.EDITOR.PREVIEW_HINT')"
            />
          </div>
          <div role="status" aria-live="polite" class="text-sm text-n-slate-11">
            <div v-if="previewRunning" class="flex items-center gap-2">
              <Spinner />
              <span>{{ t('REPORT_PANELS.EDITOR.LOADING') }}</span>
            </div>
            <span v-else-if="previewError" class="text-n-ruby-11">{{
              t('REPORT_PANELS.EDITOR.PREVIEW_ERROR')
            }}</span>
            <span v-else-if="!preview">{{
              t('REPORT_PANELS.EDITOR.INCOMPLETE')
            }}</span>
          </div>
          <PanelWidgetCard
            v-if="preview && selectedPreviewWidget"
            :key="selectedPreviewWidget.id"
            :widget="selectedPreviewWidget"
            :result="resultById[selectedPreviewWidget.id]"
            :reporting-timezone="previewPanel.reporting_timezone"
            :enable-row-navigation="false"
            :attribute-labels="attributeLabels"
            :attribute-types="attributeTypes"
            class="min-w-0 max-w-full"
            data-testid="selected-preview"
          />
        </div>

        <section
          class="min-w-0 grid content-start gap-3 rounded-xl border border-n-weak bg-n-solid-1 p-3"
          data-testid="config-panel"
        >
          <h2
            class="m-0 text-xs font-semibold tracking-wider uppercase text-n-slate-11"
          >
            {{ t('REPORT_PANELS.V2.PROPERTIES') }}
          </h2>
          <p
            v-if="validationError?.tab === 'content'"
            role="alert"
            class="text-sm text-n-ruby-11"
          >
            {{ validationError.message }}
          </p>
          <template v-if="selectedWidget">
            <PanelWidgetScope
              v-if="!legacy"
              :widget="selectedWidget"
              :panel="form"
              :filter-types="panelFilterTypes"
              :capabilities="capabilities"
              :timezone="reportingTimezone"
              @update="updateScope"
            />
            <Input
              v-model="selectedWidget.title"
              :label="t('REPORT_PANELS.EDITOR.TITLE')"
              data-testid="widget-title"
            />
            <div
              class="grid grid-cols-3 gap-2"
              role="group"
              :aria-label="t('REPORT_PANELS.EDITOR.TYPE')"
            >
              <button
                v-for="type in PANEL_TYPES"
                :key="type.value"
                type="button"
                class="flex flex-col items-center justify-center gap-1.5 rounded-lg border p-3 min-w-0 text-sm text-n-slate-12 focus-visible:ring-2 focus-visible:ring-n-brand"
                :class="
                  selectedWidget.type === type.value
                    ? 'bg-n-alpha-2 border-n-strong font-medium'
                    : 'border-n-weak hover:bg-n-alpha-2'
                "
                :aria-pressed="selectedWidget.type === type.value"
                :data-testid="`type-${type.value}`"
                @click="changeWidgetType(type.value)"
              >
                <Icon :icon="type.icon" class="size-5" />
                {{
                  t(`REPORT_PANELS.EDITOR.TYPES.${type.value.toUpperCase()}`)
                }}
              </button>
            </div>
            <template v-if="selectedWidget.type !== 'table'">
              <div class="grid gap-1.5 text-sm text-n-slate-12">
                <span>{{ t('REPORT_PANELS.FIELDS.METRIC_SOURCE') }}</span>
                <ComboBox
                  v-model="selectedWidget.source"
                  :options="metricSourceOptions"
                  :allow-deselect="false"
                  :aria-label="t('REPORT_PANELS.FIELDS.METRIC_SOURCE')"
                  teleport
                  @update:model-value="onMetricSourceChange(selectedWidget)"
                />
              </div>
              <div
                v-if="selectedWidget.source === 'preset'"
                class="grid gap-1.5 text-sm text-n-slate-12"
              >
                <span>{{ t('REPORT_PANELS.EDITOR.MEASURE') }}</span>
                <ComboBox
                  v-model="selectedWidget.metric"
                  :options="metricOptions"
                  :allow-deselect="false"
                  :aria-label="t('REPORT_PANELS.EDITOR.MEASURE')"
                  teleport
                  data-testid="metric-picker"
                />
              </div>
              <template v-else>
                <div class="grid gap-1.5 text-sm text-n-slate-12">
                  <span>{{
                    t('REPORT_PANELS.FIELDS.AGGREGATION_ENTITY')
                  }}</span>
                  <ComboBox
                    v-model="selectedWidget.aggregation_entity"
                    :options="aggregationEntityOptions"
                    :allow-deselect="false"
                    :aria-label="t('REPORT_PANELS.FIELDS.AGGREGATION_ENTITY')"
                    teleport
                    @update:model-value="
                      selectedWidget.aggregation_field = '';
                      selectedWidget.aggregation_group_field = '';
                    "
                  />
                </div>
                <div class="grid gap-1.5 text-sm text-n-slate-12">
                  <span>{{ t('REPORT_PANELS.EDITOR.MEASURE') }}</span>
                  <ComboBox
                    v-model="selectedWidget.aggregation_field"
                    :options="aggregationMeasureOptions(selectedWidget)"
                    :allow-deselect="false"
                    :aria-label="t('REPORT_PANELS.EDITOR.MEASURE')"
                    teleport
                    data-testid="aggregation-field"
                  />
                </div>
              </template>
            </template>
            <PanelTablePivotBuilder
              v-else
              :key="selectedWidget.id"
              :widget="selectedWidget"
              :table-kind-options="tableKindOptions"
              :conversation-attributes="conversationAttributes"
              :contact-attributes="contactAttributes"
              :preview-pivot="resultById[selectedWidget.id]?.pivot"
              @table-kind-change="
                kind => onTableKindChange(selectedWidget, kind)
              "
            />
            <details
              v-if="selectedWidget.type !== 'table'"
              class="grid gap-4 group"
              data-testid="advanced-options"
            >
              <summary
                class="cursor-pointer list-none text-sm font-semibold text-n-slate-12 flex items-center gap-2 rounded-sm focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
              >
                <Icon
                  icon="i-lucide-chevron-right"
                  class="size-4 shrink-0 group-open:rotate-90"
                  aria-hidden="true"
                />
                {{ t('REPORT_PANELS.EDITOR.ADVANCED') }}
              </summary>
              <div class="grid gap-4 pt-3">
                <div class="grid gap-1.5 text-sm text-n-slate-12">
                  <div class="flex items-center gap-1">
                    <span>{{ t('REPORT_PANELS.EDITOR.OPERATION') }}</span>
                    <Button
                      v-if="selectedWidget.source !== 'aggregation'"
                      v-tooltip="t('REPORT_PANELS.EDITOR.OPERATION_HINT')"
                      icon="i-lucide-info"
                      variant="ghost"
                      color="slate"
                      size="xs"
                      :aria-label="t('REPORT_PANELS.EDITOR.OPERATION_HINT')"
                    />
                  </div>
                  <ComboBox
                    :model-value="selectedOperation"
                    :options="aggregationOpOptions"
                    :disabled="selectedWidget.source !== 'aggregation'"
                    :allow-deselect="false"
                    :aria-label="t('REPORT_PANELS.EDITOR.OPERATION')"
                    teleport
                    @update:model-value="
                      selectedWidget.aggregation_op = $event;
                      onAggregationOpChange(selectedWidget);
                    "
                  />
                </div>
                <div
                  v-if="selectedWidget.type === 'chart'"
                  class="grid gap-1.5 text-sm text-n-slate-12"
                >
                  <span>{{ t('REPORT_PANELS.EDITOR.GROUP_BY') }}</span>
                  <ComboBox
                    v-model="selectedWidget.group_by"
                    :options="groupOptions"
                    :allow-deselect="false"
                    :aria-label="t('REPORT_PANELS.EDITOR.GROUP_BY')"
                    teleport
                    data-testid="chart-group"
                  />
                </div>
                <div
                  v-if="
                    selectedWidget.source === 'aggregation' &&
                    aggregationGroupFieldOptions(selectedWidget).length
                  "
                  class="grid gap-1.5 text-sm text-n-slate-12"
                >
                  <span>{{ t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE') }}</span>
                  <ComboBox
                    v-model="selectedWidget.aggregation_group_field"
                    :options="[
                      {
                        value: '',
                        label: t(
                          'REPORT_PANELS.AGGREGATIONS.GROUP_BY_CREATED_AT'
                        ),
                      },
                      ...aggregationGroupFieldOptions(selectedWidget),
                    ]"
                    :allow-deselect="false"
                    :aria-label="t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE')"
                    teleport
                  />
                </div>
              </div>
            </details>
            <Button
              :label="t('REPORT_PANELS.WIDGETS.REMOVE')"
              icon="i-lucide-trash-2"
              variant="ghost"
              color="ruby"
              size="sm"
              class="justify-self-start"
              :disabled="form.widgets.length === 1"
              @click="removeWidget(selectedIndex)"
            />
          </template>
        </section>
      </section>

      <section
        v-show="tab === 'layout'"
        class="grid gap-3 min-w-0"
        data-testid="layout-tab"
        :inert="legacy"
      >
        <p class="text-sm text-n-slate-11">
          {{ t('REPORT_PANELS.EDITOR.LAYOUT_HINT') }}
        </p>
        <draggable
          v-model="form.widgets"
          item-key="id"
          tag="ul"
          handle=".drag-handle"
          ghost-class="opacity-40"
          class="grid grid-cols-2 sm:grid-cols-4 gap-3 list-none m-0 rounded-xl border border-n-weak bg-n-solid-1 p-3"
          data-testid="layout-canvas"
        >
          <template #item="{ element }">
            <li
              class="rounded-xl border border-n-weak bg-n-solid-2 p-3 grid gap-2 content-between min-w-0"
              :class="[canvasClass(element), tileHeightClass(element)]"
              :data-testid="`tile-${element.id}`"
            >
              <div class="flex items-center gap-2 min-w-0">
                <span
                  v-tooltip="t('REPORT_PANELS.EDITOR.DRAG')"
                  class="drag-handle cursor-grab text-n-slate-10"
                  role="img"
                  :aria-label="t('REPORT_PANELS.EDITOR.DRAG')"
                >
                  <Icon icon="i-lucide-grip-vertical" class="size-4" />
                </span>
                <Icon
                  :icon="typeIcon(element.type)"
                  class="size-4 shrink-0 text-n-slate-11"
                />
                <span class="text-sm text-n-slate-12 break-words min-w-0">{{
                  widgetLabel(element)
                }}</span>
              </div>
              <div
                class="flex flex-wrap gap-1"
                role="group"
                :aria-label="t('REPORT_PANELS.EDITOR.SIZE')"
              >
                <button
                  v-for="size in WIDGET_SIZES"
                  :key="size.value"
                  type="button"
                  class="rounded-md px-2 py-1 text-xs focus-visible:ring-2 focus-visible:ring-n-brand"
                  :class="
                    widgetSize(element) === size.value
                      ? 'bg-n-alpha-2 text-n-slate-12 font-medium'
                      : 'bg-n-alpha-1 text-n-slate-11 hover:bg-n-alpha-2'
                  "
                  :aria-pressed="widgetSize(element) === size.value"
                  :data-testid="`size-${element.id}-${size.value}`"
                  @click="element.size = size.value"
                >
                  {{
                    t(`REPORT_PANELS.EDITOR.SIZES.${size.value.toUpperCase()}`)
                  }}
                </button>
              </div>
            </li>
          </template>
        </draggable>
      </section>

      <section
        v-show="tab === 'filters'"
        class="grid grid-cols-1 xl:grid-cols-2 gap-6 min-w-0 items-start"
        data-testid="filters-step"
        :inert="legacy"
      >
        <div
          class="grid gap-3 min-w-0 rounded-xl border border-n-weak bg-n-solid-1 p-3"
        >
          <p
            v-if="validationError?.tab === 'filters'"
            role="alert"
            class="text-sm text-n-ruby-11"
          >
            {{ validationError.message }}
          </p>
          <div class="grid gap-1.5 text-sm text-n-slate-12">
            <span>{{ t('REPORT_PANELS.FIELDS.DATE_PRESET') }}</span>
            <ComboBox
              v-model="form.date_preset"
              :options="datePresetOptions"
              :allow-deselect="false"
              :aria-label="t('REPORT_PANELS.FIELDS.DATE_PRESET')"
              teleport
              data-testid="date-preset"
              @update:model-value="onPresetChange"
            />
          </div>
          <div
            v-if="isCustomRange"
            class="grid grid-cols-1 sm:grid-cols-2 gap-3 min-w-0"
          >
            <Input
              v-for="(date, index) in customDateValues"
              :key="index"
              :model-value="date"
              type="date"
              :label="
                t(
                  index === 0
                    ? 'REPORT_PANELS.EDITOR.START_DATE'
                    : 'REPORT_PANELS.EDITOR.END_DATE'
                )
              "
              :data-testid="`custom-date-${index}`"
              @update:model-value="value => onCustomDateChange(index, value)"
            />
          </div>
          <div class="flex items-center gap-2 min-w-0">
            <h2 class="text-sm font-medium text-n-slate-12 flex-1">
              {{ t('REPORT_PANELS.FILTERS.TITLE') }}
            </h2>
            <Button
              v-tooltip="
                t(
                  hasMixedFilterGroups
                    ? 'REPORT_PANELS.FILTERS.MIXED_GROUPS_BANNER'
                    : 'REPORT_PANELS.FILTERS.HINT'
                )
              "
              icon="i-lucide-info"
              variant="ghost"
              color="slate"
              :aria-label="t('REPORT_PANELS.FILTERS.HINT')"
            />
            <Button
              v-if="legacy"
              v-tooltip="t('REPORT_PANELS.FILTERS.ADD')"
              icon="i-lucide-plus"
              variant="faded"
              color="slate"
              :aria-label="t('REPORT_PANELS.FILTERS.ADD')"
              :disabled="uiFilters.length >= 10"
              data-testid="add-filter"
              @click="addFilter"
            />
          </div>
          <PanelConditions
            v-if="!legacy"
            v-model="form.filters"
            :types="panelFilterTypes"
            :timezone="reportingTimezone"
          />
          <ul
            v-else
            class="grid gap-3 min-w-0 [&_button]:max-w-full [&_input]:max-w-full [&_[class*='i-ph-']]:!text-n-slate-11"
          >
            <template v-for="(filter, index) in uiFilters" :key="index">
              <ConditionRow
                v-if="index === 0"
                ref="conditionsRef"
                v-model:attribute-key="filter.attributeKey"
                v-model:filter-operator="filter.filterOperator"
                v-model:values="filter.values"
                :filter-types="panelFilterTypes"
                :show-query-operator="false"
                @remove="removeFilter(index)"
              />
              <ConditionRow
                v-else
                ref="conditionsRef"
                v-model:attribute-key="filter.attributeKey"
                v-model:filter-operator="filter.filterOperator"
                v-model:values="filter.values"
                v-model:query-operator="uiFilters[index - 1].queryOperator"
                :filter-types="panelFilterTypes"
                show-query-operator
                @remove="removeFilter(index)"
              />
            </template>
          </ul>
          <TextArea
            v-model="form.description"
            :label="t('REPORT_PANELS.FIELDS.DESCRIPTION')"
            auto-height
            min-height="3rem"
          />
          <details class="grid gap-4 group" data-testid="date-advanced">
            <summary
              class="cursor-pointer list-none text-sm font-semibold text-n-slate-12 flex items-center gap-2 rounded-sm focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
            >
              <Icon
                icon="i-lucide-chevron-right"
                class="size-4 shrink-0 group-open:rotate-90"
                aria-hidden="true"
              />
              {{ t('REPORT_PANELS.EDITOR.ADVANCED') }}
            </summary>
            <div class="grid gap-4 pt-3">
              <div v-if="legacy" class="grid gap-1.5 text-sm text-n-slate-12">
                <div class="flex items-center gap-1">
                  <span>{{ t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE') }}</span>
                  <Button
                    v-tooltip="t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE_HINT')"
                    icon="i-lucide-info"
                    size="xs"
                    variant="ghost"
                    color="slate"
                    :aria-label="t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE_HINT')"
                  />
                </div>
                <ComboBox
                  v-model="form.date_attribute"
                  :options="dateAttributeOptions"
                  :allow-deselect="false"
                  :aria-label="t('REPORT_PANELS.FIELDS.DATE_ATTRIBUTE')"
                  teleport
                />
              </div>
              <div class="flex items-center gap-2 text-sm text-n-slate-12">
                <Switch
                  v-model="form.business_hours"
                  :aria-label="t('REPORT_PANELS.FIELDS.BUSINESS_HOURS')"
                />
                {{ t('REPORT_PANELS.FIELDS.BUSINESS_HOURS') }}
              </div>
            </div>
          </details>
        </div>
        <div
          class="min-w-0 rounded-xl border border-n-weak bg-n-solid-1 p-3 grid gap-3 text-sm text-n-slate-11 break-words"
          data-testid="scope-summary"
        >
          <p class="font-medium text-n-slate-12">{{ scopeRange }}</p>
          <PanelScopeSummary
            v-if="preview && legacy"
            :panel="previewPanel"
            :result="preview"
            :attribute-labels="attributeLabels"
          />
          <p v-else class="text-n-slate-11">{{ reportingTimezone }}</p>
        </div>
      </section>
    </template>
  </div>
  <Dialog
    ref="deleteDialog"
    type="alert"
    :title="t('REPORT_PANELS.DELETE_CONFIRM.TITLE', { name: form.name })"
    :description="t('REPORT_PANELS.DELETE_CONFIRM.DESCRIPTION')"
    :confirm-button-label="t('REPORT_PANELS.DELETE')"
    :is-loading="deleting"
    @confirm="destroyPanel"
  />
  <PanelConversionReview
    v-if="legacy && originalDefinition"
    ref="conversionDialog"
    :panel-id="route.params.id"
    :original="originalDefinition"
    @accept="acceptConversion"
  />
</template>
