import { bagState, groupSupportTasks } from './supportTasks';

describe('bagState', () => {
  const limits = consumed => ({ consumed, totalCount: 500 });

  it.each([
    [0, 'ok'],
    [399, 'ok'],
    [400, 'low'],
    [499, 'low'],
    [500, 'out'],
    [620, 'out'],
  ])('says %s of 500 is %s', (consumed, kind) => {
    expect(bagState({ limits: limits(consumed) }).kind).toBe(kind);
  });

  it('caps the bar at 100 %', () => {
    expect(bagState({ limits: limits(900) }).percent).toBe(100);
  });

  it('says unlimited and not included, whatever the numbers are', () => {
    expect(bagState({ limits: limits(10), mode: 'unlimited' }).kind).toBe(
      'unlimited'
    );
    expect(bagState({ limits: limits(10), mode: 'not_included' }).kind).toBe(
      'not_included'
    );
  });

  it('treats a missing or zero total as not included', () => {
    expect(bagState({ limits: null }).kind).toBe('not_included');
    expect(bagState({ limits: { consumed: 0, totalCount: 0 } }).kind).toBe(
      'not_included'
    );
  });
});

describe('groupSupportTasks', () => {
  const row = (feature, mode, units = 0) => ({ feature, mode, units });

  it('splits by mode, biggest spender first', () => {
    const groups = groupSupportTasks([
      row('a', 'auto', 1),
      row('b', 'auto', 9),
      row('c', 'on_request', 0),
    ]);
    expect(groups.auto.map(item => item.feature)).toEqual(['b', 'a']);
    expect(groups.onRequest.map(item => item.feature)).toEqual(['c']);
  });

  it('never lists the free ones and lists the others only if they spent', () => {
    const groups = groupSupportTasks([
      row('embeddings', 'hidden', 0),
      row('quiet', 'other', 0),
      row('loud', 'other', 3),
    ]);
    expect(groups.other.map(item => item.feature)).toEqual(['loud']);
    expect(JSON.stringify(groups)).not.toContain('embeddings');
  });

  it('keeps the rows adding up to the bag', () => {
    const rows = [
      row('a', 'auto', 4),
      row('b', 'on_request', 6),
      row('c', 'other', 2),
    ];
    const groups = groupSupportTasks(rows);
    const total = [...groups.auto, ...groups.onRequest, ...groups.other].reduce(
      (sum, item) => sum + item.units,
      0
    );
    expect(total).toBe(12);
  });

  it('copes with an empty answer', () => {
    expect(groupSupportTasks(undefined)).toEqual({
      auto: [],
      onRequest: [],
      other: [],
    });
  });
});

describe('texts', () => {
  it('has the same SUPPORT_TASKS keys in Spanish and English', async () => {
    const en = (await import('dashboard/i18n/locale/en/settings.json')).default;
    const es = (await import('dashboard/i18n/locale/es/settings.json')).default;
    expect(Object.keys(es.SUPPORT_TASKS).sort()).toEqual(
      Object.keys(en.SUPPORT_TASKS).sort()
    );
  });
});
