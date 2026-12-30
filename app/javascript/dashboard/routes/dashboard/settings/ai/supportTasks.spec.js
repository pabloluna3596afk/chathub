import { bagState, groupSupportTasks } from './supportTasks';

describe('bagState', () => {
  const limits = consumed => ({
    consumed,
    totalCount: 500,
    currentAvailable: Math.max(0, 500 - consumed),
  });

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

  it.each([500, 620])(
    'keeps an exhausted plan normal with live extras (%s used)',
    consumed => {
      expect(
        bagState({
          limits: {
            ...limits(consumed),
            currentAvailable: 250,
            extraAvailable: 250,
          },
        })
      ).toEqual({ kind: 'ok', percent: 100, used: consumed, total: 500 });
    }
  );

  it('uses effective availability when extras have expired', () => {
    expect(
      bagState({ limits: { ...limits(500), extraAvailable: 0 } }).kind
    ).toBe('out');
  });

  it('says unlimited and not included, whatever the numbers are', () => {
    expect(bagState({ limits: limits(10), mode: 'unlimited' }).kind).toBe(
      'unlimited'
    );
    expect(bagState({ limits: limits(10), mode: 'not_included' }).kind).toBe(
      'not_included'
    );
  });

  it('never says "not included" because the limits are missing or have no total', () => {
    expect(bagState({ limits: null }).kind).toBe('unknown');
    expect(bagState({ limits: undefined, mode: 'included' }).kind).toBe(
      'unknown'
    );
    expect(bagState({ limits: {} }).kind).toBe('unknown');
    expect(bagState({ limits: { consumed: 7, totalCount: 0 } })).toEqual({
      kind: 'used_only',
      percent: 0,
      used: 7,
    });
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
