import { serializePanelWidget } from '../panelDefinition';

describe('block definition wire contract', () => {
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

  it('retains the selected custom date', () => {
    expect(
      serializePanelWidget({
        filter_scope: 'panel',
        date_basis: 'attribute',
        date_attribute: 'ca:delivery',
      }).date_attribute
    ).toBe('ca:delivery');
  });
});
