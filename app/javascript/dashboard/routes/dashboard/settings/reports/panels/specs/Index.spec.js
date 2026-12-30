import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import Index from '../Index.vue';
import API from 'dashboard/api/savedReportPanels';

const mocks = vi.hoisted(() => ({ push: vi.fn() }));
vi.mock('vue-router', () => ({
  useRouter: () => ({ push: mocks.push }),
  useRoute: () => ({ path: '/accounts/1/reports/panels' }),
}));
vi.mock('shared/composables/useLocale', () => ({
  useLocale: () => ({ resolvedLocale: { value: 'en' } }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountScopedRoute: (name, params) => ({ name, params }),
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/savedReportPanels', () => ({
  default: { get: vi.fn(), update: vi.fn() },
}));

describe('block panel list', () => {
  it('leaves a missing update date empty and accessible', async () => {
    API.get.mockResolvedValue({
      data: [
        { id: 43, name: 'No date', widgets: [], filters: [], updated_at: null },
      ],
    });
    const wrapper = mount(Index);
    await flushPromises();
    expect(wrapper.findAll('tbody td')[4].find('.sr-only').exists()).toBe(true);
    expect(wrapper.findAll('tbody td')[4].text()).not.toContain('\u2014');
    wrapper.unmount();
  });

  it('lists saved blocks and starts a new block panel without legacy templates', async () => {
    API.get.mockResolvedValue({
      data: [
        {
          id: 42,
          name: 'Support activity',
          date_preset: 'today',
          widgets: [{ id: 'count', type: 'block' }],
          filters: [],
          updated_at: 1797253200,
          lock_version: 2,
        },
      ],
    });
    const wrapper = mount(Index, {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', messages: { en } }),
        ],
        stubs: { Icon: true, Spinner: true },
      },
    });
    await flushPromises();
    expect(wrapper.text()).toContain('Support activity');
    expect(wrapper.text()).toContain('Tarjetas');
    expect(wrapper.findAll('a[href*="examples"]')).toHaveLength(0);
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'New panel')
      .trigger('click');
    expect(mocks.push).toHaveBeenCalledWith({
      name: 'report_panels_new',
      params: undefined,
    });
    wrapper.unmount();
  });
});
