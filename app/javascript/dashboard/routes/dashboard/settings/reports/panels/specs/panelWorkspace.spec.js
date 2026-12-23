import {
  moveBlock,
  blockLayout,
  readerOverrides,
  starterBlocks,
  reorderVisibleBlocks,
  resizeLayout,
  listHeight,
} from '../panelWorkspace';
import { previewPanelWidget } from '../panelDefinition';

describe('panel workspace', () => {
  it('sizes initial lists from two to six visible rows and preserves a chosen height', () => {
    expect([0, 2, 3, 6, 20].map(listHeight)).toEqual([2, 2, 2, 3, 3]);
    const widget = { id: 'list', block: { kind: 'table' } };
    expect(blockLayout(widget, 2)).toEqual({ width: 2, height: 2 });
    expect(blockLayout(widget, 6)).toEqual({ width: 2, height: 3 });
    expect(
      blockLayout({ ...widget, layout: { width: 3, height: 5 } }, 2)
    ).toEqual({ width: 3, height: 5 });
  });
  const widgets = [
    { id: 'a', block: { kind: 'number' } },
    { id: 'b', sheet_id: 'sales', block: { kind: 'bars' } },
    { id: 'c', block: { kind: 'text' } },
  ];

  it('reorders the flat collection and preserves blocks outside the visible page', () => {
    expect(moveBlock(widgets, 'a', 'b').map(item => item.id)).toEqual([
      'b',
      'a',
      'c',
    ]);
    expect(
      reorderVisibleBlocks(widgets, ['c', 'a']).map(item => item.id)
    ).toEqual(['c', 'b', 'a']);
    expect(widgets.map(item => item.id)).toEqual(['a', 'b', 'c']);
  });
  it('snaps resizing by grid columns and rows and enforces per-kind minimums', () => {
    expect(resizeLayout(widgets[0], 'both', 300, 80, 1188)).toEqual({
      width: 2,
      height: 3,
    });
    expect(resizeLayout(widgets[1], 'both', -900, -900, 1188)).toEqual({
      width: 2,
      height: 3,
    });
    expect(resizeLayout(widgets[0], 'width', 9000, 9000, 1188)).toEqual({
      width: 4,
      height: 2,
    });
  });
  it('keeps explicit dimensions and supplies defaults for old definitions', () => {
    expect(widgets.map(blockLayout).map(layout => layout.width)).toEqual([
      1, 2, 4,
    ]);
    expect(
      blockLayout({ ...widgets[0], layout: { width: 3, height: 2 } })
    ).toEqual({ width: 3, height: 2 });
    const preview = previewPanelWidget({
      ...widgets[0],
      sheet_id: 'sales',
      layout: { width: 3, height: 2 },
    });
    expect(preview).not.toHaveProperty('sheet_id');
    expect(preview).not.toHaveProperty('layout');
  });

  it('removes saved filters when a reader chooses all, without editing saved data', () => {
    const saved = [
      { attribute_key: 'inbox_id', custom_attribute_type: '', values: [1] },
    ];
    const overrides = readerOverrides(saved, {
      filters: [],
      date_preset: 'today',
      custom_since: null,
      custom_until: null,
    });
    expect(overrides.filters).toEqual([
      {
        attribute_key: 'inbox_id',
        custom_attribute_type: '',
        operation: 'remove',
      },
    ]);
    expect(saved[0].values).toEqual([1]);
  });

  it('creates nine supported defaults with independent identities', () => {
    const catalog = {
      sources: {
        conversations: [
          'conversations_count',
          'resolved_count',
          'resolved_percent',
        ],
        contacts: ['contacts_count'],
        messages: ['incoming_messages_count', 'outgoing_messages_count'],
      },
    };
    const first = starterBlocks(catalog, key => key);
    const second = starterBlocks(catalog, key => key);
    expect(first).toHaveLength(9);
    expect(new Set([...first, ...second].map(item => item.id)).size).toBe(18);
    expect(
      first.every(item => !('sheet_id' in item) && item.block.calculation)
    ).toBe(true);
    expect(starterBlocks({ sources: {} }, key => key)).toEqual([]);
  });
});
