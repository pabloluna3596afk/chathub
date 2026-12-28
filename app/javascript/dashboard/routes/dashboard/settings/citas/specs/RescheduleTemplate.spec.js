import { flushPromises, shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createMemoryHistory, createRouter } from 'vue-router';
import CitasStepMessages from '../CitasStepMessages.vue';
import { buildTemplateState } from '../useCitasPanel';
import en from 'dashboard/i18n/locale/en/calendarActivationKit.json';
import es from 'dashboard/i18n/locale/es/calendarActivationKit.json';

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountScopedRoute: name => ({ name }) }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/integrations/calendar', () => ({
  default: { getActivationKit: vi.fn().mockResolvedValue({ data: {} }) },
}));

describe('reschedule template catalog', () => {
  it('counts the fourth function returned by the server for a WhatsApp destination', () => {
    const results = Object.fromEntries(
      ['confirmation', 'cancellation', 'reminder', 'reschedule'].map(key => [
        key,
        {
          destinations: [
            {
              waba_id: 'business',
              state: 'usable',
              channels: [{ name: 'Appointments' }],
            },
          ],
        },
      ])
    );
    const state = buildTemplateState({ results });
    expect(state.functions).toHaveLength(4);
    expect(state.functions.every(item => item.aggregate === 'approved')).toBe(
      true
    );
    expect(state.accounts[0].templates.reschedule.state).toBe('approved');
  });

  it.each([
    ['en', 1, '4 of 4 approved'],
    ['en', 2, '2 of 2 accounts with all 4 approved'],
    ['es', 1, '4 de 4 aprobados'],
    ['es', 2, '2 de 2 cuentas con los 4 aprobados'],
  ])(
    'renders the fourth-template summary in %s for %i accounts',
    async (locale, count, expected) => {
      const templateData = {
        results: Object.fromEntries(
          ['confirmation', 'cancellation', 'reminder', 'reschedule'].map(
            key => [
              key,
              {
                draft_exists: true,
                destinations: Array.from({ length: count }, (_, index) => ({
                  waba_id: String(index),
                  state: 'usable',
                  channels: [],
                })),
              },
            ]
          )
        ),
      };
      const wrapper = shallowMount(CitasStepMessages, {
        props: {
          connected: true,
          expanded: true,
          templateData,
          templateState: buildTemplateState(templateData),
          refresh: vi.fn(),
        },
        global: {
          plugins: [
            createI18n({ legacy: false, locale, messages: { en, es } }),
            createRouter({ history: createMemoryHistory(), routes: [] }),
          ],
          stubs: {
            CitasSettingsSection: {
              props: ['status'],
              template: '<p>{{ status }}</p>',
            },
          },
        },
      });
      await flushPromises();
      expect(wrapper.text()).toBe(expected);
      wrapper.unmount();
    }
  );
});
