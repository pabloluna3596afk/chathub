export const OPPORTUNITY_SORT_ORDERS = [
  'recent_movement',
  'oldest_movement',
  'amount_desc',
  'amount_asc',
  ...['name', 'stage', 'owner', 'source', 'inbox', 'status'].flatMap(key => [
    `${key}_asc`,
    `${key}_desc`,
  ]),
];
export const DEFAULT_OPPORTUNITY_SORT = OPPORTUNITY_SORT_ORDERS[0];

export const opportunityTableSort = sort => {
  if (sort === 'recent_movement') return { sort: 'movement', order: '' };
  if (sort === 'oldest_movement') return { sort: 'movement', order: '-' };
  const [key, direction] = sort.split('_');
  return { sort: key, order: direction === 'desc' ? '-' : '' };
};
export const opportunitySortFromTable = ({ sort, order }) => {
  if (sort === 'movement')
    return order === '-' ? 'oldest_movement' : 'recent_movement';
  return `${sort}_${order === '-' ? 'desc' : 'asc'}`;
};

export const compareOpportunities =
  (sort = DEFAULT_OPPORTUNITY_SORT) =>
  (a, b) => {
    if (['oldest_movement', 'recent_movement'].includes(sort)) {
      const priority =
        Number(Boolean(a.status && a.status !== 'open')) -
        Number(Boolean(b.status && b.status !== 'open'));
      if (priority) return priority;
      if (a.status && a.status !== 'open') return b.id - a.id;
    }
    let difference;
    if (sort.endsWith('_asc') || sort.endsWith('_desc')) {
      const [key, direction] = sort.split('_');
      const value = row =>
        ({
          name: row.contact?.name?.toLowerCase(),
          stage: row.stage?.position,
          amount: row.amount == null ? null : Number(row.amount),
          owner: row.assignee?.name?.toLowerCase(),
          source: row.source,
          inbox: row.inboxName?.toLowerCase(),
          status: row.status,
        })[key];
      const left = value(a);
      const right = value(b);
      if (left == null && right != null) return 1;
      if (left != null && right == null) return -1;
      difference = left < right ? -1 : Number(left > right);
      if (direction === 'desc') difference *= -1;
    } else {
      difference =
        (a.movementAt ?? a.stageEnteredAt ?? 0) -
        (b.movementAt ?? b.stageEnteredAt ?? 0);
      if (sort !== 'oldest_movement') difference *= -1;
    }
    return difference || b.id - a.id;
  };

export const movedOpportunity = (record, stage, now = Date.now() / 1000) => ({
  ...record,
  stage: {
    id: stage.id,
    name: stage.name,
    kind: stage.kind,
    color: stage.color,
    position: stage.position,
    systemKey: stage.systemKey,
    staleAfterDays: stage.staleAfterDays,
  },
  stageEnteredAt: now,
  movementAt: Math.max(now, record.movementAt || 0),
});

export const opportunityMovementDays = (record, now = Date.now() / 1000) =>
  Math.max(
    0,
    Math.floor((now - (record.movementAt ?? record.stageEnteredAt)) / 86400)
  );
