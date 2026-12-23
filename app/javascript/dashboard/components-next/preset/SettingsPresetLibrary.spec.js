import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { defineComponent, h, ref } from 'vue';
import SettingsPresetLibrary from './SettingsPresetLibrary.vue';
import SettingsPresetsAPI from 'dashboard/api/settingsPresets';
import es from 'dashboard/i18n/locale/es/settingsPresets.json';
import en from 'dashboard/i18n/locale/en/settingsPresets.json';

vi.mock('dashboard/api/settingsPresets', () => ({
  default: { get: vi.fn(), create: vi.fn() },
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: ref(true) }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const items = [
  {
    id: 'table_number',
    group: 'food',
    title: 'Mesa',
    description: 'Mesa del pedido',
    resources: [],
  },
  {
    id: 'party_size',
    group: 'food',
    title: 'Número de personas',
    description: 'Comensales',
    resources: [],
  },
  {
    id: 'clothing_size',
    group: 'store',
    title: 'Talla',
    description: 'Talla del producto',
    resources: [],
  },
];

const DialogStub = defineComponent({
  emits: ['confirm'],
  setup(_, { expose, emit, slots }) {
    expose({ open: vi.fn(), close: vi.fn() });
    return () =>
      h('div', [
        slots.default?.(),
        h(
          'button',
          { 'data-testid': 'activate', onClick: () => emit('confirm') },
          'Confirm'
        ),
      ]);
  },
});

describe('SettingsPresetLibrary business filter and batch selection', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    SettingsPresetsAPI.get.mockResolvedValue({ data: { items } });
    SettingsPresetsAPI.create.mockResolvedValue({ data: { resources: [] } });
  });

  it.each(['es', 'en'])(
    'filters by business type and keeps a selection across groups in %s',
    async locale => {
      const wrapper = mount(SettingsPresetLibrary, {
        props: { area: 'attributes' },
        global: {
          plugins: [
            createI18n({ legacy: false, locale, messages: { es, en } }),
          ],
          stubs: { Dialog: DialogStub },
          directives: { tooltip: {} },
        },
      });
      await wrapper.find('button').trigger('click');
      await flushPromises();
      const filter = wrapper.get('select');
      expect(filter.element.labels[0].textContent).toContain(
        locale === 'es' ? 'Rubro' : 'Business type'
      );
      await filter.setValue('food');
      expect(wrapper.findAll('article')).toHaveLength(2);
      await wrapper
        .get('[data-testid="preset-table_number"] button')
        .trigger('click');
      await wrapper
        .get('[data-testid="preset-party_size"] button')
        .trigger('click');
      await filter.setValue('store');
      expect(wrapper.findAll('article')).toHaveLength(1);
      await wrapper
        .get('[data-testid="preset-clothing_size"] button')
        .trigger('click');
      await filter.setValue('food');
      expect(
        wrapper
          .get('[data-testid="preset-table_number"] button')
          .attributes('aria-pressed')
      ).toBe('true');
      await wrapper.get('[data-testid="activate"]').trigger('click');
      await flushPromises();
      expect(SettingsPresetsAPI.create).toHaveBeenCalledWith({
        area: 'attributes',
        preset_ids: ['table_number', 'party_size', 'clothing_size'],
      });
      expect(wrapper.emitted('activated')).toHaveLength(1);
    }
  );
});
