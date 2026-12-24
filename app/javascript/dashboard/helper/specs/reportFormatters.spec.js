import { formatReportDate, formatReportDuration } from '../reportFormatters';

describe('localized report values', () => {
  it.each([
    [0, '0 s'],
    [30, '30 s'],
    [59.9, '59 s'],
    [60, '1 min'],
    [90, '1 min 30 s'],
    [3600, '1 h'],
    [3660, '1 h 1 min'],
    [86400, '1 d'],
    [90000, '1 d 1 h'],
  ])('formats %s seconds in Spanish', (seconds, expected) => {
    expect(formatReportDuration(seconds, 'es')).toBe(expected);
  });

  it('changes units with the active language', () => {
    expect(formatReportDuration(3660, 'en')).toBe('1 hr 1 min');
    expect(formatReportDuration(3660, 'es')).toBe('1 h 1 min');
  });

  it('supports the regional locale names used by the dashboard', () => {
    const date = new Date(2026, 11, 23, 12);
    expect(formatReportDate(date, 'day', 'pt_BR')).toBe(
      formatReportDate(date, 'day', 'pt-BR')
    );
    expect(formatReportDuration(30, 'zh_CN')).toBe(
      formatReportDuration(30, 'zh-CN')
    );
  });

  it('formats day, week, month and year buckets in the requested language', () => {
    const date = new Date(2026, 11, 23, 12);
    expect(formatReportDate(date, 'day', 'es')).toBe('23 dic');
    expect(formatReportDate(date, 'day', 'en')).toBe('Dec 23');
    expect(formatReportDate(date, 'week', 'es')).toBe('20 dic - 26 dic');
    expect(formatReportDate(date, 'month', 'es')).toBe('dic 2026');
    expect(formatReportDate(date, 'year', 'es')).toBe('2026');
  });
});
