import en from 'dashboard/i18n/locale/en/report.json';
import es from 'dashboard/i18n/locale/es/report.json';

describe('panel list business language', () => {
  it.each([
    ['en', en],
    ['es', es],
  ])('%s avoids internal configuration terms', (_, messages) => {
    const { DESCRIPTION, EMPTY, LIST } = messages.REPORT_PANELS;
    expect(
      [
        DESCRIPTION,
        EMPTY,
        LIST.SCOPE_HINT,
        ...Object.values(LIST.COLUMNS),
      ].join(' ')
    ).not.toMatch(/widgets|status\s*=/i);
    expect(LIST.SCOPE_HINT.length).toBeLessThan(180);
  });

  it('keeps list translation keys in parity', () => {
    expect(Object.keys(en.REPORT_PANELS.LIST)).toEqual(
      Object.keys(es.REPORT_PANELS.LIST)
    );
    expect(Object.keys(en.REPORT_PANELS.LIST.COLUMNS)).toEqual(
      Object.keys(es.REPORT_PANELS.LIST.COLUMNS)
    );
  });
});
