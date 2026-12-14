import { createI18n } from 'vue-i18n';
import { mount } from '@vue/test-utils';
import { buildPanelTemplate, PANEL_TEMPLATE_KEYS } from '../panelTemplates';
import defaults from 'shared/constants/defaultReportPanels.json';
import PanelScopeSummary from '../components/PanelScopeSummary.vue';
import { panelTimezoneOffset } from '../panelConstants';
import en from 'dashboard/i18n/locale/en/report.json';
import es from 'dashboard/i18n/locale/es/report.json';

describe('panel templates and effective scope', () => {
  it.each(['en', 'es'])(
    'reuses every existing default definition with localized labels (%s)',
    locale => {
      const { t } = createI18n({
        legacy: false,
        locale,
        messages: { en, es },
      }).global;
      PANEL_TEMPLATE_KEYS.forEach((key, index) => {
        const draft = buildPanelTemplate(key, t);
        expect(draft.date_preset).toBe(defaults[index].date_preset);
        expect(draft.widgets.map(({ title, ...config }) => config)).toEqual(
          defaults[index].widgets.map(({ title, ...config }) => config)
        );
        expect(
          draft.widgets.every(widget => !widget.title.includes('REPORT_PANELS'))
        ).toBe(true);
        draft.widgets[0].metric = 'changed';
        expect(buildPanelTemplate(key, t).widgets[0].metric).toBe(
          'conversations_count'
        );
      });
    }
  );

  it('requires real compatible conversation attributes for commercial data', () => {
    const { t } = createI18n({
      legacy: false,
      locale: 'es',
      messages: { es },
    }).global;
    const attributes = [
      { attribute_key: 'etapa', attribute_display_type: 6 },
      { attribute_key: 'importe', attribute_display_type: 2 },
      { attribute_key: 'web', attribute_display_type: 4 },
    ];
    expect(buildPanelTemplate('commercial', t)).toBeNull();
    expect(
      buildPanelTemplate('commercial', t, {
        stage: 'fake',
        amount: 'importe',
        attributes,
      })
    ).toBeNull();
    expect(
      buildPanelTemplate('commercial', t, {
        stage: 'etapa',
        amount: 'web',
        attributes,
      })
    ).toBeNull();
    const draft = buildPanelTemplate('commercial', t, {
      stage: 'etapa',
      amount: 'importe',
      attributes,
    });
    expect(draft.widgets[0]).toMatchObject({
      title: 'Importes registrados por etapa',
      columns: ['name', 'conversations_count', 'ca:importe__sum'],
      pivot: { row_attribute: 'ca:etapa' },
    });
    expect(draft.filters).toEqual([]);
    expect(buildPanelTemplate('missing', t)).toBeNull();
  });

  it('retains the viewed range during customization and rejects malformed route dates', () => {
    const t = key => key;
    expect(
      buildPanelTemplate('attention', t, { since: '100', until: '200' })
    ).toMatchObject({
      date_preset: 'custom',
      custom_since: 100,
      custom_until: 200,
    });
    expect(
      buildPanelTemplate('attention', t, { since: '200', until: '100' })
    ).toBeNull();
    expect(
      buildPanelTemplate('attention', t, { since: ['100'], until: '200' })
    ).toBeNull();
  });

  it.each(['en', 'es'])(
    'shows server dates, account zone, custom date field, filters and business-hour applicability (%s)',
    locale => {
      const wrapper = mount(PanelScopeSummary, {
        props: {
          panel: {
            reporting_timezone: 'America/Guayaquil',
            date_preset: 'last_7_days',
            date_attribute: 'ca:sale_date',
            business_hours: true,
            filters: [
              {
                attribute_key: 'status',
                filter_operator: 'equal_to',
                values: ['open'],
                query_operator: 'or',
              },
              {
                attribute_key: 'stage',
                filter_operator: 'equal_to',
                values: ['Qualified'],
              },
            ],
          },
          result: {
            since: Date.parse('2026-10-14T05:00:00Z') / 1000,
            until: Date.parse('2026-10-21T04:59:59Z') / 1000,
          },
          attributeLabels: { 'ca:sale_date': 'Sale date', 'ca:stage': 'Stage' },
        },
        global: {
          plugins: [
            createI18n({ legacy: false, locale, messages: { en, es } }),
          ],
        },
      });
      expect(wrapper.text()).toContain('America/Guayaquil');
      expect(wrapper.text()).toContain(
        locale === 'es'
          ? '14 oct 2026 – 20 oct 2026'
          : 'Oct 14, 2026 – Oct 20, 2026'
      );
      expect(wrapper.text()).toContain('Sale date');
      expect(wrapper.text()).toContain('Stage');
      expect(wrapper.text()).toContain(
        locale === 'es' ? 'Estado es Abierta' : 'Status is Open'
      );
      expect(wrapper.text()).toContain(
        (locale === 'es' ? es : en).REPORT_PANELS.SCOPE.BUSINESS
      );
      expect(wrapper.text()).not.toContain(
        (locale === 'es' ? es : en).REPORT_PANELS.SCOPE.ALL_STATUSES
      );
      wrapper.unmount();
    }
  );

  it('uses the account offset for previews, chart buckets and exports regardless of browser zone', () => {
    expect(panelTimezoneOffset('America/Guayaquil')).toBe(-5);
    expect(panelTimezoneOffset('UTC')).toBe(0);
  });

  it('retains English sources for Spanish keys while Crowdin syncs new copy and excludes CJK and voseo', () => {
    const keys = object =>
      Object.entries(object)
        .flatMap(([key, value]) =>
          typeof value === 'object'
            ? keys(value).map(child => `${key}.${child}`)
            : [key]
        )
        .sort();
    expect(keys(en.REPORT_PANELS)).toEqual(
      expect.arrayContaining(keys(es.REPORT_PANELS))
    );
    const copy = JSON.stringify([
      es.REPORT_PANELS.TEMPLATES,
      es.REPORT_PANELS.SCOPE,
      es.REPORT_PANELS.EXPORT_STATUS,
    ]);
    expect(copy).not.toMatch(
      /[\u3400-\u9fff\uf900-\ufaff]|\b(vos|tenés|podés|elegí|hacé|querés)\b/i
    );
  });
});
