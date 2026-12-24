import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import { auditLogFiltersFromQuery } from 'dashboard/helper/auditlogHelper';
import {
  auditFilterQuery,
  dateWindowQuery,
  useAuditLogFilters,
} from './useAuditLogFilters';

vi.mock('vue-i18n', async importOriginal => ({
  ...(await importOriginal()),
  useI18n: () => ({ t: key => key, locale: { value: 'en' } }),
}));

const filtersFor = query => {
  let result;
  mount({
    template: '<div />',
    setup() {
      result = useAuditLogFilters(
        ref(auditLogFiltersFromQuery(query)),
        ref(query.range)
      );
      return {};
    },
  });
  return Object.fromEntries(result.value.map(filter => [filter.key, filter]));
};

describe('audit log filters', () => {
  it('reads the values from the URL', () => {
    const { range, type, sort } = filtersFor({
      type: 'Inbox,Team,Bogus',
      sort: 'asc',
      range: 'last30days',
      since: '100',
      until: '200',
    });
    expect(type.value).toEqual(['Inbox', 'Team']);
    expect(sort).toMatchObject({ value: 'asc', persistent: true });
    expect(range.value).toBe('last30days');
  });

  it('shows a window without a known name as custom', () => {
    const { range } = filtersFor({ since: '86400', until: '200000' });
    expect(range.value).toBe('custom');
    expect(range.options.at(-1).label).toContain('–');
    expect(filtersFor({}).range.value).toBe('');
  });

  it('writes the values to the URL', () => {
    expect(auditFilterQuery('type', ['Inbox', 'Team'])).toEqual({
      type: 'Inbox,Team',
    });
    expect(auditFilterQuery('type', [])).toEqual({ type: undefined });
    expect(auditFilterQuery('sort', 'desc')).toEqual({ sort: undefined });
    expect(auditFilterQuery('range', '')).toEqual({
      range: undefined,
      since: undefined,
      until: undefined,
    });
    const week = auditFilterQuery('range', 'last7days');
    expect(week.range).toBe('last7days');
    expect(week.until - week.since).toBe(7 * 86400 - 1);
  });

  it('widens a custom window to whole days', () => {
    const payload = dateWindowQuery(
      new Date(2026, 7, 3, 13, 4, 5),
      new Date(2026, 7, 12),
      'custom'
    );
    expect(new Date(payload.since * 1000)).toEqual(new Date(2026, 7, 3));
    expect(new Date(payload.until * 1000)).toEqual(
      new Date(2026, 7, 12, 23, 59, 59)
    );
  });
});
