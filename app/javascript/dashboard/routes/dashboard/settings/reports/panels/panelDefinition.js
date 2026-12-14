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
