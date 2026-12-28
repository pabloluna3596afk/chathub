vi.mock('dashboard/composables/useCalendarTime', () => ({
  useCalendarTime: () => ({
    formatEventWhen: (value, locale) =>
      new Intl.DateTimeFormat(locale, {
        timeZone: 'America/Guayaquil',
        dateStyle: 'medium',
        timeStyle: 'short',
      }).format(new Date(value)),
  }),
}));
import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import OpportunityHistory from '../OpportunityHistory.vue';
import en from 'dashboard/i18n/locale/en/en.json';

const reasons = [
  ['created', 'Created (Manual)'],
  ['manual', 'Ana moved it to "Quote"'],
  ['drag', 'Ana moved it to "Quote"'],
  ['won', 'Ana marked it as won'],
  ['lost', 'Ana marked it as lost'],
  ['reopened', 'Ana reopened it'],
  ['stage_deleted', 'Moved to "Quote" after a stage was deleted'],
  ['contact_merged', 'Contact merged; moved to "Quote"'],
];
const i18n = createI18n({ legacy: false, locale: 'en', messages: { en } });
describe('OpportunityHistory', () => {
  it.each(reasons)('describes real backend reason %s', (reason, text) => {
    const wrapper = mount(OpportunityHistory, {
      props: {
        source: 'manual',
        entries: [
          {
            id: 1,
            reason,
            actorName: 'Ana',
            actorType: 'user',
            toStageName: 'Quote',
            createdAt: 1796734800,
          },
        ],
      },
      global: { plugins: [i18n] },
    });
    expect(wrapper.get('li').text()).toContain(text);
    expect(wrapper.get('time').attributes('datetime')).toBe(
      '2026-12-08T13:00:00.000Z'
    );
  });
  it('says when there is no activity', () => {
    const wrapper = mount(OpportunityHistory, {
      props: { source: 'manual' },
      global: { plugins: [i18n] },
    });
    expect(wrapper.find('ol').exists()).toBe(false);
    expect(wrapper.text()).toContain('No activity yet');
  });
  it('preserves newest-first API order, limits to five and expands the available history', async () => {
    const entries = Array.from({ length: 8 }, (_, index) => ({
      id: 8 - index,
      reason: 'manual',
      actorType: 'system',
      toStageName: `Stage ${8 - index}`,
      createdAt: 1796734800 - index,
    }));
    const wrapper = mount(OpportunityHistory, {
      props: { entries, source: 'manual' },
      global: { plugins: [i18n] },
    });
    expect(wrapper.findAll('li')).toHaveLength(5);
    expect(wrapper.findAll('li')[0].text()).toContain('Stage 8');
    await wrapper.get('button').trigger('click');
    expect(wrapper.findAll('li')).toHaveLength(8);
    expect(wrapper.find('button').exists()).toBe(false);
  });
});
