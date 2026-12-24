export const resourceNote = resource =>
  resource.attributes.actions?.find(
    action => action.action_name === 'add_private_note'
  )?.action_params[0];

// The details worth showing for a resource that will be created. Empty when
// the row already says everything (for example a label).
export const resourceFields = (resource, t) => {
  if (resource.exists) return [];
  const {
    attribute_key: key,
    attribute_display_type: type,
    attribute_model: model,
    attribute_values: values,
    content,
  } = resource.attributes;

  return [
    { label: t('SETTINGS_PRESETS.KEY'), value: key },
    {
      label: t('SETTINGS_PRESETS.TYPE'),
      value: type && t(`SETTINGS_PRESETS.TYPES.${type}`),
    },
    {
      label: t('SETTINGS_PRESETS.MODEL'),
      value: model && t(`SETTINGS_PRESETS.MODELS.${model}`),
    },
    { label: t('SETTINGS_PRESETS.VALUES'), value: values?.join(', ') },
    { label: '', value: content },
    { label: t('SETTINGS_PRESETS.NOTE'), value: resourceNote(resource) },
  ].filter(field => field.value);
};

export const resourceName = resource =>
  resource.existing_name ||
  resource.attributes.attribute_display_name ||
  resource.attributes.name ||
  resource.attributes.title ||
  resource.attributes.short_code;

// Whether opening the row's details would show anything beyond the row itself.
export const hasDetails = (item, area, t) =>
  area === 'macros' ||
  item.resources.some(resource => resourceFields(resource, t).length > 0);
