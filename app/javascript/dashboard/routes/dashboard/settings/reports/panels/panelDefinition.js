export const serializePanelWidget = widget => {
  const active = { ...widget };
  if (active.filter_scope === 'panel') {
    ['filters', 'date_preset', 'custom_since', 'custom_until'].forEach(key => {
      delete active[key];
    });
  }
  if (active.date_basis !== 'attribute') active.date_attribute = '';
  return active;
};

export const previewPanelWidget = widget => {
  const active = serializePanelWidget(widget);
  delete active.title;
  delete active.size;
  delete active.sheet_id;
  delete active.layout;
  return {
    ...active,
    block: {
      ...active.block,
      color: 'blue',
      format: 'auto',
      decimals: 0,
      goal: null,
      auto_title: true,
    },
  };
};
