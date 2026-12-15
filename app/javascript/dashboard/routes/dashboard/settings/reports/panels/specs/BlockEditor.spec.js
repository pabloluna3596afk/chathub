import { computed, nextTick } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import es from 'dashboard/i18n/locale/es/report.json';
import Edit from '../Edit.vue';
import API from 'dashboard/api/savedReportPanels';

const mocks = vi.hoisted(() => ({ replace: vi.fn(), dispatch: vi.fn() }));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { id: '42' }, query: {} }),
  useRouter: () => ({ replace: mocks.replace, push: vi.fn() }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: mocks.dispatch }),
  useMapGetter: () => computed(() => []),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: computed(() => ({
      reporting_timezone: 'America/Guayaquil',
    })),
    accountScopedRoute: (name, params) => ({ name, params }),
  }),
}));
vi.mock('dashboard/api/savedReportPanels', () => ({
  default: {
    capabilities: vi.fn(),
    create: vi.fn(),
    update: vi.fn(),
    show: vi.fn(),
  },
}));

describe('block editor page', () => {
  it('loads persisted blocks directly in the reader', async () => {
    API.show.mockResolvedValue({
      data: {
        id: 42,
        name: 'Team activity',
        timezone: 'America/Guayaquil',
        schema_version: 2,
        date_preset: 'today',
        filters: [],
        widgets: [
          {
            id: 'heading',
            type: 'block',
            title: 'Support',
            filter_scope: 'panel',
            block: { kind: 'text', auto_title: false },
          },
        ],
        lock_version: 3,
      },
    });
    const wrapper = mount(Edit, {
      props: { initialReader: true },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', messages: { en, es } }),
        ],
        stubs: { BlockLiveCard: true, Icon: true, Dialog: true },
      },
    });
    await flushPromises();
    expect(API.show).toHaveBeenCalledWith('42');
    expect(wrapper.get('h1').text()).toBe('Team activity');
    expect(wrapper.findAll('aside')).toHaveLength(0);
    expect(wrapper.find('block-live-card-stub').exists()).toBe(true);
    wrapper.unmount();
  });
  it('opens saved panels in the same reader and restores the editor controls', async () => {
    const i18n = createI18n({
      legacy: false,
      locale: 'en',
      messages: { en, es },
    });
    const wrapper = mount(Edit, {
      props: { isNew: true, initialReader: true },
      global: {
        plugins: [i18n],
        stubs: { BlockLiveCard: true, Icon: true, Dialog: true },
      },
    });
    await flushPromises();
    expect(wrapper.findAll('aside')).toHaveLength(0);
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Back to editing')
      .trigger('click');
    expect(wrapper.findAll('aside')).toHaveLength(2);
    wrapper.unmount();
  });
  beforeEach(() => {
    mocks.replace.mockReset();
    mocks.dispatch.mockResolvedValue();
    API.capabilities.mockResolvedValue({
      data: { blocks: { sources: {}, attributes: [], groups: [] } },
    });
    API.create.mockResolvedValue({ data: { id: 12, lock_version: 0 } });
  });

  it('localizes the untouched default name when account language finishes loading', async () => {
    const i18n = createI18n({
      legacy: false,
      locale: 'en',
      messages: { en, es },
    });
    const wrapper = mount(Edit, {
      props: { isNew: true },
      global: {
        plugins: [i18n],
        stubs: { BlockLiveCard: true, Icon: true, Dialog: true },
      },
    });
    await flushPromises();
    i18n.global.locale.value = 'es';
    await nextTick();
    expect(wrapper.get('h1').text()).toBe('Nuevo panel');
    wrapper.unmount();
  });

  it('saves a newly added incomplete block and opens its persisted editor', async () => {
    const i18n = createI18n({
      legacy: false,
      locale: 'en',
      messages: { en, es },
    });
    const wrapper = mount(Edit, {
      props: { isNew: true },
      global: {
        plugins: [i18n],
        stubs: {
          BlockLiveCard: true,
          BlockInspector: true,
          Icon: true,
          Dialog: true,
        },
      },
    });
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text().includes('A large number'))
      .trigger('click');
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Save panel')
      .trigger('click');
    await flushPromises();
    expect(API.create).toHaveBeenCalledWith({
      saved_report_panel: expect.objectContaining({
        schema_version: 2,
        widgets: [
          expect.objectContaining({
            type: 'block',
            block: expect.objectContaining({
              kind: 'number',
              data_source: null,
            }),
          }),
        ],
      }),
    });
    expect(mocks.replace).toHaveBeenCalledWith({
      name: 'report_panels_edit',
      params: { id: 12 },
    });
    wrapper.unmount();
  });
});
