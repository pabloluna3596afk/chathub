export const OPPORTUNITY_SORT_ORDERS = [
  'recent_movement',
  'oldest_movement',
  'amount_desc',
  'amount_asc',
];
export const DEFAULT_OPPORTUNITY_SORT = OPPORTUNITY_SORT_ORDERS[0];

export const compareOpportunities =
  (sort = DEFAULT_OPPORTUNITY_SORT) =>
  (a, b) => {
    if (sort === 'oldest_movement') {
      const priority =
        Number(a.status !== 'open') - Number(b.status !== 'open');
      if (priority) return priority;
    }
    let difference;
    if (sort === 'amount_desc' || sort === 'amount_asc') {
      if (a.amount == null && b.amount != null) return 1;
      if (a.amount != null && b.amount == null) return -1;
      difference = Number(a.amount) - Number(b.amount);
      if (sort === 'amount_desc') difference *= -1;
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
