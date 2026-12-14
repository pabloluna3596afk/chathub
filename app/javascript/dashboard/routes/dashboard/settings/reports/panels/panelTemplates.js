import defaults from 'shared/constants/defaultReportPanels.json';
import { emptyPanel, normalizeAttrDisplayType } from './panelConstants';

export const PANEL_TEMPLATE_KEYS = ['attention', 'agents', 'month'];

export const commercialAttributeOptions = attributes => ({
  stages: attributes.filter(attr =>
    ['list', 'text'].includes(normalizeAttrDisplayType(attr))
  ),
  amounts: attributes.filter(attr =>
    ['number', 'currency'].includes(normalizeAttrDisplayType(attr))
  ),
});

export const attributeKey = attr => attr.attribute_key || attr.attributeKey;
export const attributeName = attr =>
  attr.attribute_display_name || attr.attributeDisplayName;

// Route query values are strings; carry a viewed range into customization.
const withViewedRange = (panel, { since, until }) => {
  if (since === undefined && until === undefined) return panel;
  if (
    typeof since !== 'string' ||
    typeof until !== 'string' ||
    !/^\d+$/.test(since) ||
    !/^\d+$/.test(until) ||
    Number(since) > Number(until)
  )
    return null;
  return {
    ...panel,
    date_preset: 'custom',
    custom_since: Number(since),
    custom_until: Number(until),
  };
};

export const buildPanelTemplate = (
  key,
  t,
  { stage, amount, attributes = [], since, until } = {}
) => {
  const index = PANEL_TEMPLATE_KEYS.indexOf(key);
  if (index !== -1) {
    const source = JSON.parse(JSON.stringify(defaults[index]));
    return withViewedRange(
      {
        ...emptyPanel(),
        ...source,
        name: t(`REPORT_PANELS.TEMPLATES.${key.toUpperCase()}.TITLE`),
        description: t(
          `REPORT_PANELS.TEMPLATES.${key.toUpperCase()}.DESCRIPTION`
        ),
        widgets: source.widgets.map(widget => ({
          ...widget,
          title:
            widget.type === 'metric'
              ? t(`REPORT_PANELS.METRICS.${widget.metric}`)
              : t(`REPORT_PANELS.TEMPLATES.WIDGETS.${widget.id}`),
        })),
      },
      { since, until }
    );
  }
  if (key !== 'commercial') return null;
  const options = commercialAttributeOptions(attributes);
  if (
    !options.stages.some(attr => attributeKey(attr) === stage) ||
    !options.amounts.some(attr => attributeKey(attr) === amount)
  )
    return null;
  const measure = `ca:${amount}__sum`;
  return withViewedRange(
    {
      ...emptyPanel(),
      name: t('REPORT_PANELS.TEMPLATES.COMMERCIAL.TITLE'),
      description: t('REPORT_PANELS.TEMPLATES.COMMERCIAL.DESCRIPTION'),
      widgets: [
        {
          id: 'w_commercial_registered',
          type: 'table',
          title: t('REPORT_PANELS.TEMPLATES.COMMERCIAL.REGISTERED'),
          table_kind: 'pivot',
          columns: ['name', 'conversations_count', measure],
          pivot: { row_attribute: `ca:${stage}` },
        },
      ],
    },
    { since, until }
  );
};
