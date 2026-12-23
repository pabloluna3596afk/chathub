import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { defineComponent, h, ref } from 'vue';
import SettingsPresetLibrary from './SettingsPresetLibrary.vue';
import SettingsPresetsAPI from 'dashboard/api/settingsPresets';
import es from 'dashboard/i18n/locale/es/settingsPresets.json';
import en from 'dashboard/i18n/locale/en/settingsPresets.json';
import esComponents from 'dashboard/i18n/locale/es/components.json';
import enComponents from 'dashboard/i18n/locale/en/components.json';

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
    'selects only available options and clears only that group in %s',
    async locale => {
      SettingsPresetsAPI.get.mockResolvedValue({
        data: {
          items: [...items, { ...items[0], id: 'installed', installed: true }],
        },
      });
      const wrapper = mount(SettingsPresetLibrary, {
        props: { area: 'attributes' },
        global: {
          plugins: [
            createI18n({
              legacy: false,
              locale,
              messages: {
                es: { ...esComponents, ...es },
                en: { ...enComponents, ...en },
              },
            }),
          ],
          stubs: { Dialog: DialogStub },
          directives: { tooltip: {} },
        },
      });
      await wrapper.find('button').trigger('click');
      await flushPromises();
      await wrapper.findAll('[role="tab"]')[2].trigger('click');
      await wrapper
        .get('[data-testid="preset-clothing_size"] button')
        .trigger('click');
      await wrapper.findAll('[role="tab"]')[1].trigger('click');
      const selectAll = wrapper
        .findAll('button')
        .find(
          button =>
            button.text() ===
            (locale === 'es' ? 'Seleccionar los 2' : 'Select all 2')
        );
      await selectAll.trigger('click');
      expect(
        wrapper.findAll('article button[aria-pressed="true"]')
      ).toHaveLength(2);
      expect(
        wrapper.get('[data-testid="preset-installed"] button').element.disabled
      ).toBe(true);
      await wrapper
        .findAll('button')
        .find(
          button =>
            button.text() ===
            (locale === 'es' ? 'Quitar selección' : 'Clear selection')
        )
        .trigger('click');
      expect(
        wrapper.findAll('article button[aria-pressed="true"]')
      ).toHaveLength(0);
      await wrapper.findAll('[role="tab"]')[2].trigger('click');
      expect(
        wrapper
          .get('[data-testid="preset-clothing_size"] button')
          .attributes('aria-pressed')
      ).toBe('true');
    }
  );

  it('keeps the existing server macro limit notice after selecting a whole group', async () => {
    const message = 'Estos presets superarían el límite de macros de tu plan.';
    SettingsPresetsAPI.create.mockRejectedValueOnce({
      response: { data: { error: message } },
    });
    const wrapper = mount(SettingsPresetLibrary, {
      props: { area: 'macros' },
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'es',
            messages: { es: { ...esComponents, ...es } },
          }),
        ],
        stubs: { Dialog: DialogStub },
        directives: { tooltip: {} },
      },
    });
    await wrapper.find('button').trigger('click');
    await flushPromises();
    await wrapper.findAll('[role="tab"]')[1].trigger('click');
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Seleccionar los 2')
      .trigger('click');
    await wrapper.get('[data-testid="activate"]').trigger('click');
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toContain(message);
    expect(wrapper.emitted('activated')).toBeUndefined();
    expect(wrapper.findAll('article button[aria-pressed="true"]')).toHaveLength(
      2
    );
  });

  it.each(['es', 'en'])(
    'filters by business type and keeps a selection across groups in %s',
    async locale => {
      const wrapper = mount(SettingsPresetLibrary, {
        props: { area: 'attributes' },
        global: {
          plugins: [
            createI18n({
              legacy: false,
              locale,
              messages: {
                es: { ...esComponents, ...es },
                en: { ...enComponents, ...en },
              },
            }),
          ],
          stubs: { Dialog: DialogStub },
          directives: { tooltip: {} },
        },
      });
      await wrapper.find('button').trigger('click');
      await flushPromises();
      expect(wrapper.find('select').exists()).toBe(false);
      expect(wrapper.findAll('[role="tab"]').map(tab => tab.text())).toEqual(
        locale === 'es'
          ? ['Todos', 'Comida', 'Tienda', 'Citas', 'Servicios']
          : ['All', 'Food', 'Store', 'Appointments', 'Services']
      );
      await wrapper.findAll('[role="tab"]')[1].trigger('click');
      expect(wrapper.findAll('article')).toHaveLength(2);
      expect(wrapper.findAll('section h3')).toHaveLength(0);
      await wrapper
        .get('[data-testid="preset-table_number"] button')
        .trigger('click');
      await wrapper
        .get('[data-testid="preset-party_size"] button')
        .trigger('click');
      await wrapper.findAll('[role="tab"]')[2].trigger('click');
      expect(wrapper.findAll('article')).toHaveLength(1);
      await wrapper
        .get('[data-testid="preset-clothing_size"] button')
        .trigger('click');
      await wrapper.findAll('[role="tab"]')[1].trigger('click');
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
