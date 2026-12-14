import { zonedTimeToUtc } from 'date-fns-tz';

const RESOURCE_KEYS = new Set([
  'inbox_id',
  'team_id',
  'assignee_id',
  'assigned_agent_id',
  'contact_id',
  'campaign_id',
]);
const NUMERIC_TYPES = new Set(['number', 'numeric', 'currency', 'percent']);

export const canonicalPanelFilters = (filters, types, timezone = 'UTC') =>
  filters.map(filter => {
    const key = filter.attribute_key;
    const type = types.find(
      item =>
        (item.attributeKey === key || item.sourceAttributeKey === key) &&
        (!filter.custom_attribute_type ||
          item.customAttributeType === filter.custom_attribute_type)
    );
    let entity = filter.custom_attribute_type || '';
    if (!entity && type?.attributeModel === 'customAttributes') {
      entity = 'conversation_attribute';
    }
    const numeric =
      (!entity && RESOURCE_KEYS.has(key)) ||
      NUMERIC_TYPES.has(type?.dataType || type?.attributeDisplayType) ||
      filter.filter_operator === 'days_before';
    return {
      attribute_key: key,
      custom_attribute_type: entity,
      filter_operator: filter.filter_operator,
      values: filter.values.map(value => {
        if (numeric) return Number(value);
        if (
          type?.attributeDisplayType === 'datetime' &&
          !/(?:Z|[+-]\d{2}:\d{2})$/.test(value)
        )
          return zonedTimeToUtc(value, timezone).toISOString();
        return value;
      }),
      query_operator: null,
    };
  });

export const panelDateBasis = widget => {
  if (widget.source === 'aggregation') {
    return widget.aggregation_entity === 'contacts'
      ? 'contact_created'
      : 'conversation_created';
  }
  if (widget.metric === 'contacts_count') return 'contact_created';
  return [
    'incoming_messages_count',
    'outgoing_messages_count',
    'avg_first_response_time',
    'avg_resolution_time',
    'reply_time',
    'resolutions_count',
  ].includes(widget.metric)
    ? 'event'
    : 'conversation_created';
};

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
