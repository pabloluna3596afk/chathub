import { newBlock } from './panelBlocks';

export const GRID_COLUMNS = 4;
export const GRID_ROW_HEIGHT = 68;
export const GRID_GAP = 12;
export const MINIMUM_LAYOUT = {
  number: [1, 2],
  meter: [1, 2],
  text: [1, 1],
  line: [2, 3],
  bars: [2, 3],
  donut: [2, 3],
  table: [2, 2],
};
const LIST_MIN_ROWS = 2;
const LIST_MAX_ROWS = 6;
const LIST_ROW_HEIGHT = 27;
const LIST_FRAME_HEIGHT = 48;
export const listHeight = rows =>
  Math.ceil(
    (LIST_FRAME_HEIGHT +
      Math.max(LIST_MIN_ROWS, Math.min(LIST_MAX_ROWS, rows)) * LIST_ROW_HEIGHT +
      GRID_GAP) /
      (GRID_ROW_HEIGHT + GRID_GAP)
  );
export const blockLayout = (widget, rows = 0) => {
  const [width, height] = MINIMUM_LAYOUT[widget.block.kind];
  return {
    width: Math.max(
      width,
      Math.min(
        GRID_COLUMNS,
        widget.layout?.width || (widget.block.kind === 'text' ? 4 : width)
      )
    ),
    height: Math.max(
      height,
      Math.min(
        6,
        widget.layout?.height ||
          (widget.block.kind === 'table' ? listHeight(rows) : height)
      )
    ),
  };
};
export const moveBlock = (widgets, id, targetId) => {
  const result = [...widgets];
  const source = result.findIndex(widget => widget.id === id);
  const target = result.findIndex(widget => widget.id === targetId);
  if (source < 0 || target < 0 || source === target) return widgets;
  result.splice(target, 0, result.splice(source, 1)[0]);
  return result;
};
export const reorderVisibleBlocks = (widgets, ids) => {
  const selected = new Set(ids);
  const blocks = new Map(widgets.map(widget => [widget.id, widget]));
  let index = 0;
  return widgets.map(widget => {
    if (!selected.has(widget.id)) return widget;
    const next = blocks.get(ids[index]);
    index += 1;
    return next;
  });
};
export const resizeLayout = (widget, axis, dx, dy, gridWidth) => {
  const current = blockLayout(widget);
  const [minimumWidth, minimumHeight] = MINIMUM_LAYOUT[widget.block.kind];
  return {
    width:
      axis === 'height'
        ? current.width
        : Math.max(
            minimumWidth,
            Math.min(
              4,
              current.width + Math.round(dx / ((gridWidth + GRID_GAP) / 4))
            )
          ),
    height:
      axis === 'width'
        ? current.height
        : Math.max(
            minimumHeight,
            Math.min(
              6,
              current.height + Math.round(dy / (GRID_ROW_HEIGHT + GRID_GAP))
            )
          ),
  };
};

export const DATA_RECIPES = [
  {
    id: 'conversations',
    source: 'conversations',
    calculation: 'conversations_count',
    kind: 'number',
  },
  {
    id: 'resolved',
    source: 'conversations',
    calculation: 'resolved_count',
    kind: 'number',
  },
  {
    id: 'resolution',
    source: 'conversations',
    calculation: 'resolved_percent',
    kind: 'number',
  },
  {
    id: 'contacts',
    source: 'contacts',
    calculation: 'contacts_count',
    kind: 'number',
  },
  {
    id: 'daily',
    source: 'conversations',
    calculation: 'conversations_count',
    kind: 'bars',
    group: 'day',
    title: 'PER_DAY',
  },
  {
    id: 'agents',
    source: 'conversations',
    calculation: 'conversations_count',
    kind: 'table',
    group: 'agent',
    title: 'BY_AGENT',
  },
  {
    id: 'channels',
    source: 'messages',
    calculation: 'incoming_messages_count',
    kind: 'table',
    group: 'channel',
    title: 'BY_CHANNEL',
  },
  {
    id: 'incoming',
    source: 'messages',
    calculation: 'incoming_messages_count',
    kind: 'number',
  },
  {
    id: 'outgoing',
    source: 'messages',
    calculation: 'outgoing_messages_count',
    kind: 'number',
  },
  {
    id: 'appointments',
    source: 'appointments',
    calculation: 'appointments_count',
    kind: 'number',
  },
  {
    id: 'confirmed',
    source: 'appointments',
    calculation: 'confirmed_percent',
    kind: 'number',
  },
];
export const availableRecipes = catalog =>
  DATA_RECIPES.filter(item =>
    catalog.sources?.[item.source]?.includes(item.calculation)
  );
export const recipeBlock = (recipe, t) => {
  const widget = newBlock(recipe.kind);
  widget.block = {
    ...widget.block,
    data_source: recipe.source,
    calculation: recipe.calculation,
    group: recipe.group || null,
    auto_title: !recipe.title,
  };
  widget.title = recipe.title
    ? t(`PANEL_SIMPLE.${recipe.title}`)
    : t(`PANEL_BLOCKS.CALCULATIONS.${recipe.calculation}`);
  if (recipe.kind !== 'table') widget.layout = blockLayout(widget);
  if (recipe.source === 'appointments') widget.date_basis = 'appointment_start';
  return widget;
};
export const starterBlocks = (catalog, t) =>
  availableRecipes(catalog)
    .filter(item => item.source !== 'appointments')
    .slice(0, 9)
    .map(item => recipeBlock(item, t));

export const readerOverrides = (savedFilters, form) => ({
  filters: [
    ...form.filters.map(filter => ({ ...filter, operation: 'set' })),
    ...savedFilters
      .filter(
        saved =>
          !form.filters.some(
            filter =>
              filter.attribute_key === saved.attribute_key &&
              filter.custom_attribute_type === saved.custom_attribute_type
          )
      )
      .map(({ attribute_key, custom_attribute_type }) => ({
        attribute_key,
        custom_attribute_type,
        operation: 'remove',
      })),
  ],
  range: {
    date_preset: form.date_preset,
    custom_since: form.custom_since,
    custom_until: form.custom_until,
  },
});
