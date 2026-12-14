import {
  canonicalPanelFilters,
  panelDateBasis,
  serializePanelWidget,
} from '../panelDefinition';

describe('panel definition wire contract', () => {
  it('sends resource IDs and numeric attributes as numbers without changing enum values', () => {
    const filters = canonicalPanelFilters(
      [
        {
          attribute_key: 'inbox_id',
          values: ['42'],
          filter_operator: 'equal_to',
        },
        {
          attribute_key: 'amount',
          values: ['25'],
          filter_operator: 'is_greater_than',
        },
        {
          attribute_key: 'status',
          values: ['open'],
          filter_operator: 'equal_to',
        },
      ],
      [
        {
          attributeKey: 'amount',
          attributeModel: 'customAttributes',
          attributeDisplayType: 'currency',
        },
      ]
    );
    expect(filters.map(filter => filter.values)).toEqual([
      [42],
      [25],
      ['open'],
    ]);
    expect(filters[1].custom_attribute_type).toBe('conversation_attribute');
    expect(filters.every(filter => filter.query_operator === null)).toBe(true);
  });

  it('serializes only the active scope without mutating the own draft', () => {
    const widget = {
      filter_scope: 'panel',
      filters: [{ attribute_key: 'status' }],
      date_preset: 'last_30_days',
      date_basis: 'event',
    };
    expect(serializePanelWidget(widget)).toEqual({
      filter_scope: 'panel',
      date_basis: 'event',
      date_attribute: '',
    });
    expect(widget.filters).toHaveLength(1);
    expect(
      serializePanelWidget({ ...widget, filter_scope: 'custom' }).filters
    ).toEqual(widget.filters);
  });

  it('proposes event dates for response measures and contact creation for contact aggregates', () => {
    expect(panelDateBasis({ metric: 'avg_first_response_time' })).toBe('event');
    expect(panelDateBasis({ metric: 'contacts_count' })).toBe(
      'contact_created'
    );
    expect(
      panelDateBasis({ source: 'aggregation', aggregation_entity: 'contacts' })
    ).toBe('contact_created');
  });
});
