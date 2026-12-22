import { newBlock } from './panelBlocks';

export const sheetWidgets = (widgets, sheetId) =>
  widgets.filter(widget => (widget.sheet_id || 'main') === sheetId);

export const moveBlock = (widgets, id, targetId) => {
  const moving = widgets.find(widget => widget.id === id);
  const target = widgets.find(widget => widget.id === targetId);
  if (!moving || !target || moving === target) return widgets;
  if ((moving.sheet_id || 'main') !== (target.sheet_id || 'main'))
    return widgets;
  const result = [...widgets];
  result.splice(result.indexOf(moving), 1);
  result.splice(widgets.indexOf(target), 0, moving);
  return result;
};

export const blockLayout = widget => ({
  width: widget.layout?.width || { number: 1, text: 4 }[widget.block.kind] || 2,
  height: widget.layout?.height || 1,
});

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

export const PANEL_TEMPLATES = ['support', 'messages', 'appointments'];

export const templateBlocks = (key, sheetId, t, catalog) => {
  const recipes = {
    support: [
      ['number', 'conversations', 'conversations_count'],
      ['number', 'conversations', 'resolved_percent'],
      ['bars', 'conversations', 'conversations_count', 'agent'],
    ],
    messages: [
      ['number', 'messages', 'incoming_messages_count'],
      ['number', 'messages', 'outgoing_messages_count'],
      ['bars', 'messages', 'incoming_messages_count', 'channel'],
    ],
    appointments: [
      ['number', 'appointments', 'appointments_count'],
      ['number', 'appointments', 'confirmed_percent'],
      ['line', 'appointments', 'appointments_count', 'day'],
    ],
  };
  return (recipes[key] || [])
    .filter(([, source, calculation]) =>
      catalog.sources?.[source]?.includes(calculation)
    )
    .map(([kind, source, calculation, group]) => {
      const widget = newBlock(kind);
      widget.sheet_id = sheetId;
      widget.block = {
        ...widget.block,
        data_source: source,
        calculation,
        group: group || null,
      };
      if (source === 'appointments') widget.date_basis = 'appointment_start';
      widget.title = t(`PANEL_BLOCKS.CALCULATIONS.${calculation}`);
      return widget;
    });
};
