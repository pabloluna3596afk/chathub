import {
  sheetWidgets,
  moveBlock,
  blockLayout,
  readerOverrides,
  templateBlocks,
  PANEL_TEMPLATES,
} from '../panelWorkspace';
import { previewPanelWidget } from '../panelDefinition';

describe('panel workspace', () => {
  const widgets = [
    { id: 'a', block: { kind: 'number' } },
    { id: 'b', sheet_id: 'sales', block: { kind: 'bars' } },
    { id: 'c', block: { kind: 'text' } },
  ];

  it('maps old blocks to the main sheet and keeps foreign sheets out of moves', () => {
    expect(sheetWidgets(widgets, 'main').map(widget => widget.id)).toEqual([
      'a',
      'c',
    ]);
    expect(moveBlock(widgets, 'a', 'b')).toBe(widgets);
    expect(moveBlock(widgets, 'a', 'c').map(widget => widget.id)).toEqual([
      'b',
      'c',
      'a',
    ]);
    expect(widgets.map(widget => widget.id)).toEqual(['a', 'b', 'c']);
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

  it('creates independent editable templates with fresh block identities and supported calculations', () => {
    const catalog = {
      sources: {
        conversations: ['conversations_count', 'resolved_percent'],
        messages: ['incoming_messages_count', 'outgoing_messages_count'],
        appointments: ['appointments_count', 'confirmed_percent'],
      },
    };
    const first = PANEL_TEMPLATES.flatMap(key =>
      templateBlocks(key, 'one', messageKey => messageKey, catalog)
    );
    const second = templateBlocks('support', 'two', key => key, catalog);
    expect(first).toHaveLength(9);
    expect(new Set([...first, ...second].map(widget => widget.id)).size).toBe(
      12
    );
    first[0].block.calculation = 'resolved_count';
    expect(second[0].block.calculation).toBe('conversations_count');
    expect(
      templateBlocks('support', 'one', key => key, { sources: {} })
    ).toEqual([]);
  });
});
