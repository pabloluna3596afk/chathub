import {
  compareOpportunities,
  movedOpportunity,
  OPPORTUNITY_SORT_ORDERS,
  opportunityTableSort,
  opportunitySortFromTable,
} from '../opportunityOrder';
const rows = [
  { id: 1, amount: null, movementAt: 50 },
  { id: 2, amount: '0', movementAt: 10 },
  { id: 3, amount: '100', movementAt: 20 },
  { id: 4, amount: '100', movementAt: 20 },
];
describe('opportunity order shared by live updates and drag destination', () => {
  it.each(OPPORTUNITY_SORT_ORDERS)(
    'round trips table direction and saved %s',
    sort => {
      expect(opportunitySortFromTable(opportunityTableSort(sort))).toBe(sort);
    }
  );
  it('keeps closed sales behind open ones for oldest movement only', () => {
    const closed = { id: 9, status: 'won', movementAt: 1 };
    const open = { id: 8, status: 'open', movementAt: 10 };
    expect(
      [closed, open].sort(compareOpportunities('oldest_movement'))
    ).toEqual([open, closed]);
    expect(
      [open, closed].sort(compareOpportunities('recent_movement'))
    ).toEqual([open, closed]);
  });
  it('keeps stage metadata without retaining the destination column records', () => {
    const result = movedOpportunity(rows[0], {
      id: 2,
      kind: 'open',
      opportunities: rows,
    });
    expect(result.stage).toMatchObject({ id: 2, kind: 'open' });
    expect(result.stage).not.toHaveProperty('opportunities');
  });
  it.each([
    ['recent_movement', [1, 4, 3, 2]],
    ['oldest_movement', [2, 4, 3, 1]],
    ['amount_desc', [4, 3, 2, 1]],
    ['amount_asc', [2, 4, 3, 1]],
  ])('%s preserves zero, null-last amounts and id ties', (sort, ids) => {
    expect([...rows].sort(compareOpportunities(sort)).map(r => r.id)).toEqual(
      ids
    );
  });
  it.each(OPPORTUNITY_SORT_ORDERS)(
    '%s predicts the same gap and final destination',
    sort => {
      const moving = movedOpportunity(
        { id: 5, amount: '50', movementAt: 2 },
        { id: 2 },
        60
      );
      const ordered = [...rows].sort(compareOpportunities(sort));
      let index = ordered.findIndex(
        row => compareOpportunities(sort)(moving, row) < 0
      );
      if (index < 0) index = ordered.length;
      ordered.splice(index, 0, moving);
      expect(ordered).toEqual(
        [...rows, moving].sort(compareOpportunities(sort))
      );
    }
  );
});
