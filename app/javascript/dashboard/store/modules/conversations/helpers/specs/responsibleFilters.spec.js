import { describe, expect, it } from 'vitest';
import { matchesFilters } from '../filterHelpers';

describe('saved views use the visible status and the current assignee', () => {
  const human = {
    id: 131,
    status: 'open',
    display_status: 'open',
    meta: { assignee: { id: 1 }, assignee_type: 'User' },
  };
  const ai = {
    id: 132,
    status: 'pending',
    display_status: 'open',
    captain_state: 'ai',
    meta: { assignee: { id: 1 }, assignee_type: 'Captain::Assistant' },
  };
  const nobody = {
    id: 133,
    status: 'open',
    display_status: 'open',
    meta: { assignee: null, assignee_type: null },
  };
  const conditions = operator => [
    {
      attribute_key: 'status',
      filter_operator: 'equal_to',
      values: ['open'],
      query_operator: 'and',
    },
    {
      attribute_key: 'assignee_id',
      filter_operator: operator,
      values: operator.includes('equal_to') ? [1] : [],
      query_operator: null,
    },
  ];

  it.each([
    ['equal_to', [131]],
    ['not_equal_to', []],
    ['is_present', [131, 132]],
    ['is_not_present', [133]],
  ])(
    'matches the server for %s, including identical IDs with different types',
    (operator, ids) => {
      expect(
        [human, ai, nobody]
          .filter(row => matchesFilters(row, conditions(operator)))
          .map(row => row.id)
      ).toEqual(ids);
    }
  );

  it('keeps the same row when responsibility passes from AI to a person and back', () => {
    const rows = [human, ai, nobody];
    const filter = conditions('is_present');
    const handedOver = {
      ...ai,
      status: 'open',
      captain_state: 'passed',
      meta: human.meta,
    };
    const returnedToAI = { ...handedOver, ...ai };
    [ai, handedOver, returnedToAI].forEach(updated => {
      const visible = rows
        .map(row => (row.id === updated.id ? updated : row))
        .filter(row => matchesFilters(row, filter));
      expect(visible.map(row => row.id)).toEqual([131, 132]);
    });
  });

  it('uses the shared visible-status rule when only Captain state is provided', () => {
    const { display_status: unused, ...event } = ai;
    expect(matchesFilters(event, conditions('is_present'))).toBe(true);
  });

  it('excludes AI from the pending filter and keeps manually pending conversations', () => {
    const pending = [
      {
        attribute_key: 'status',
        filter_operator: 'equal_to',
        values: ['pending'],
      },
    ];
    expect(matchesFilters(ai, pending)).toBe(false);
    expect(
      matchesFilters(
        { ...nobody, status: 'pending', display_status: 'pending' },
        pending
      )
    ).toBe(true);
  });
});
