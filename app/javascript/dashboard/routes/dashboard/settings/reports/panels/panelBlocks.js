export const BLOCK_TYPES = [
  { kind: 'number', icon: 'i-lucide-hash', span: 'md:col-span-1' },
  { kind: 'line', icon: 'i-lucide-chart-line', span: 'md:col-span-2' },
  { kind: 'bars', icon: 'i-lucide-chart-column', span: 'md:col-span-2' },
  { kind: 'donut', icon: 'i-lucide-chart-pie', span: 'md:col-span-2' },
  { kind: 'table', icon: 'i-lucide-table', span: 'md:col-span-2' },
  { kind: 'meter', icon: 'i-lucide-gauge', span: 'md:col-span-2' },
  { kind: 'text', icon: 'i-lucide-type', span: 'md:col-span-4' },
];
export const BLOCK_COLORS = {
  blue: {
    text: 'text-n-blue-11',
    fill: 'fill-n-blue-9',
    stroke: 'stroke-n-blue-9',
    swatch: 'bg-n-blue-9',
  },
  green: {
    text: 'text-n-teal-11',
    fill: 'fill-n-teal-9',
    stroke: 'stroke-n-teal-9',
    swatch: 'bg-n-teal-9',
  },
  amber: {
    text: 'text-n-amber-11',
    fill: 'fill-n-amber-9',
    stroke: 'stroke-n-amber-9',
    swatch: 'bg-n-amber-9',
  },
  violet: {
    text: 'text-n-violet-11',
    fill: 'fill-n-violet-9',
    stroke: 'stroke-n-violet-9',
    swatch: 'bg-n-violet-9',
  },
};
export const BLOCK_PERIODS = [
  'today',
  'this_week',
  'last_7_days',
  'this_month',
  'last_month',
];
export const BLOCK_SOURCES = {
  conversations: 'i-lucide-messages-square',
  contacts: 'i-lucide-users',
  messages: 'i-lucide-mail',
  appointments: 'i-lucide-calendar',
  attributes: 'i-lucide-list-filter',
  calculated: 'i-lucide-calculator',
};
export const needsGroup = block =>
  !['number', 'meter', 'text'].includes(block.kind);
export const calculationKey = block => {
  if (block.data_source === 'attributes')
    return `${block.attribute_id}:${block.operation}`;
  if (block.data_source === 'calculated')
    return `${block.calculation}:${block.operation || ''}`;
  return block.calculation;
};
export const missingStep = widget => {
  if (widget.block.kind === 'text') return null;
  const block = widget.block;
  if (!block.data_source) return 1;
  if (
    block.data_source === 'attributes'
      ? !block.attribute_id || !block.operation
      : !block.calculation
  )
    return 2;
  if (needsGroup(block) && !block.group) return 3;
  return null;
};
export const newBlock = kind => ({
  id: crypto.randomUUID(),
  type: 'block',
  title: '',
  filter_scope: 'panel',
  date_basis: 'event',
  size: { number: 'sm', text: 'full' }[kind] || 'md',
  block: {
    kind,
    data_source: null,
    calculation: null,
    attribute_id: null,
    operation: null,
    group: null,
    color: 'blue',
    goal: null,
    format: 'auto',
    decimals: 0,
    auto_title: true,
  },
});
export const blockUnit = (block, catalog) => {
  if (['count', 'distinct'].includes(block.operation)) return 'count';
  if (block.operation === 'checked_percent') return 'percent';
  if (block.data_source === 'calculated')
    return catalog.calculations?.find(item => item.id === block.calculation)
      ?.unit;
  if (block.data_source === 'attributes') {
    const field = catalog.attributes?.find(
      item => item.id === block.attribute_id
    );
    return field?.unit || field?.type;
  }
  return block.calculation?.endsWith('percent') ? 'percent' : 'count';
};
export const valueTypeLabel = (block, catalog, t, resultUnit) => {
  const unit = resultUnit || blockUnit(block, catalog);
  const currency = /^[A-Z]{3}$/.test(unit);
  if (['date', 'datetime'].includes(unit))
    return t(`PANEL_BLOCKS.DATA_TYPES.${unit}`);
  if (currency && ['auto', 'currency'].includes(block.format))
    return t('PANEL_BLOCKS.MONEY_VALUE', { currency: unit });
  if (
    block.format === 'percent' ||
    (block.format === 'auto' && unit === 'percent')
  )
    return t('PANEL_BLOCKS.PERCENT_VALUE');
  const calculation = catalog.calculations?.find(
    item => item.id === block.calculation
  );
  if (
    block.data_source === 'calculated' &&
    unit === 'number' &&
    calculation?.expression.operator === 'divide'
  )
    return t('PANEL_BLOCKS.RATIO_VALUE');
  return t('PANEL_BLOCKS.QUANTITY_VALUE');
};

export const periodLabel = (preset, t) =>
  t(
    preset === 'last_7_days'
      ? 'PANEL_BLOCKS.LAST_SEVEN_DAYS'
      : `PANEL_BLOCKS.PERIODS.${preset}`
  );

export const resultDateRange = (context, locale, accountTimezone) => {
  if (!context) return '';
  const formatter = new Intl.DateTimeFormat(locale, {
    dateStyle: 'medium',
    timeZone: context.timezone,
  });
  const range = `${formatter.format(context.since * 1000)} \u2013 ${formatter.format(context.until * 1000)}`;
  return context.timezone === accountTimezone
    ? range
    : `${range} \u00b7 ${context.timezone}`;
};

export const blockCalculations = (catalog, source, t) => {
  if (source === 'calculated')
    return (catalog.calculations || [])
      .filter(item => !item.unavailable)
      .flatMap(item => {
        let operations =
          item.unit === 'percent'
            ? ['avg', 'min', 'max']
            : ['sum', 'avg', 'min', 'max'];
        if (item.scope === 'metric') operations = [null];
        return operations.map(operation => ({
          value: `${item.id}:${operation || ''}`,
          calculation: item.id,
          operation,
          label: operation
            ? `${t(`PANEL_BLOCKS.OPERATIONS.${operation}`)} · ${item.name}`
            : item.name,
          tag: valueTypeLabel({ format: 'auto', operation }, {}, t, item.unit),
        }));
      });
  if (source === 'attributes')
    return (catalog.attributes || []).flatMap(field =>
      field.operations.map(operation => ({
        value: `${field.id}:${operation}`,
        label: `${t(`PANEL_BLOCKS.OPERATIONS.${operation}`)} · ${field.label}`,
        tag: valueTypeLabel(
          {
            data_source: 'attributes',
            attribute_id: field.id,
            operation,
            format: 'auto',
          },
          catalog,
          t
        ),
        attribute_id: field.id,
        operation,
      }))
    );
  return (catalog.sources?.[source] || []).map(calculation => ({
    value: calculation,
    calculation,
    label: t(`PANEL_BLOCKS.CALCULATIONS.${calculation}`),
    tag: t(
      `PANEL_BLOCKS.DATA_TYPES.${calculation.endsWith('percent') ? 'percent' : 'number'}`
    ),
  }));
};
export const blockGroups = (catalog, block, contactOwnerEnabled) => {
  const field = catalog.attributes?.find(
    item => item.id === block.attribute_id
  );
  const contact =
    (block.data_source === 'contacts' &&
      block.calculation === 'contacts_count') ||
    field?.entity === 'contact' ||
    catalog.calculations?.find(item => item.id === block.calculation)
      ?.entity === 'contact' ||
    catalog.calculations
      ?.find(item => item.id === block.calculation)
      ?.groupEntities?.includes('contact');
  return [
    ...(catalog.groups || []).filter(
      group =>
        !contact ||
        (!['channel', 'inbox'].includes(group) &&
          (group !== 'agent' || contactOwnerEnabled))
    ),
    ...(catalog.attributes || [])
      .filter(item => item.groupable && (!contact || item.entity === 'contact'))
      .map(item => `attribute:${item.id}`),
  ];
};
export const blockDates = (catalog, block, t) => {
  const options = [{ value: 'event', label: t('PANEL_BLOCKS.CREATED_AT') }];
  const calculation = catalog.calculations?.find(
    item => item.id === block.calculation
  );
  if (
    block.data_source === 'appointments' ||
    calculation?.sources?.join() === 'appointments'
  )
    return [
      {
        value: 'appointment_start',
        label: t('PANEL_BLOCKS.APPOINTMENT_START'),
      },
      ...options,
    ];
  const entity = {
    conversations: 'conversation',
    contacts: block.calculation === 'contacts_count' ? 'contact' : null,
    attributes: catalog.attributes?.find(
      field => field.id === block.attribute_id
    )?.entity,
    calculated: catalog.calculations?.find(
      item => item.id === block.calculation
    )?.entity,
  }[block.data_source];
  return [
    ...options,
    ...(catalog.attributes || [])
      .filter(field => field.date_axis && field.entity === entity)
      .map(field => ({ value: `ca:${field.key}`, label: field.label })),
  ];
};
export const withChannel = (filters, inboxIds) => [
  ...filters.filter(filter => filter.attribute_key !== 'inbox_id'),
  ...(inboxIds.length
    ? [
        {
          attribute_key: 'inbox_id',
          custom_attribute_type: '',
          filter_operator: 'equal_to',
          values: inboxIds,
          query_operator: null,
        },
      ]
    : []),
];
export const groupLabel = (group, catalog, t) =>
  group?.startsWith('attribute:')
    ? catalog.attributes?.find(field => `attribute:${field.id}` === group)
        ?.label || t('PANEL_BLOCKS.UNAVAILABLE')
    : t(`PANEL_BLOCKS.GROUPS.${group}`);
export const blockTitle = (widget, catalog, t) => {
  const block = widget.block;
  if (!block.auto_title) return widget.title;
  if (block.kind === 'text')
    return widget.title || t('PANEL_BLOCKS.NEW_SECTION');
  const options = blockCalculations(catalog, block.data_source, t);
  const calculation = options.find(
    option => option.value === calculationKey(block)
  );
  if (!calculation) return t('PANEL_BLOCKS.NEW_CARD');
  const group =
    needsGroup(block) && block.group && block.group !== 'none'
      ? ` ${groupLabel(block.group, catalog, t).toLocaleLowerCase()}`
      : '';
  return `${calculation.label}${group}`;
};

export const cardTypeLabel = (block, catalog, t) =>
  block.kind === 'number'
    ? `${t('PANEL_BLOCKS.TYPES.number')} · ${valueTypeLabel(block, catalog, t)}`
    : t(`PANEL_BLOCKS.TYPES.${block.kind}`);
