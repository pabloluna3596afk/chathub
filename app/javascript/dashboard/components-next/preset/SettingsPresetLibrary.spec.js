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
      await wrapper
        .findAll(
          '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
        )[2]
        .trigger('click');
      await wrapper
        .get('[data-testid="preset-clothing_size"] button')
        .trigger('click');
      await wrapper
        .findAll(
          '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
        )[1]
        .trigger('click');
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
      await wrapper
        .findAll(
          '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
        )[2]
        .trigger('click');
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
    await wrapper
      .findAll(
        '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
      )[1]
      .trigger('click');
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
      expect(
        wrapper
          .findAll(
            '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
          )
          .map(tab => tab.text())
      ).toEqual(
        locale === 'es'
          ? ['Todos', 'Comida', 'Tienda', 'Citas', 'Servicios']
          : ['All', 'Food', 'Store', 'Appointments', 'Services']
      );
      await wrapper
        .findAll(
          '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
        )[1]
        .trigger('click');
      expect(wrapper.findAll('article')).toHaveLength(2);
      expect(wrapper.findAll('section h3')).toHaveLength(0);
      await wrapper
        .get('[data-testid="preset-table_number"] button')
        .trigger('click');
      await wrapper
        .get('[data-testid="preset-party_size"] button')
        .trigger('click');
      await wrapper
        .findAll(
          '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
        )[2]
        .trigger('click');
      expect(wrapper.findAll('article')).toHaveLength(1);
      await wrapper
        .get('[data-testid="preset-clothing_size"] button')
        .trigger('click');
      await wrapper
        .findAll(
          '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
        )[1]
        .trigger('click');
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

const mountLibrary = area =>
  mount(SettingsPresetLibrary, {
    props: { area },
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
const label = (id, name, extra = {}) => ({
  id,
  group: 'food',
  target: 'contact',
  title: `Título ${id}`,
  description: `Descripción ${id}`,
  display_name: name,
  resources: [
    {
      kind: 'labels',
      key: id,
      exists: false,
      attributes: { title: name },
      ...extra,
    },
  ],
});
const openLibrary = async wrapper => {
  await wrapper.find('button').trigger('click');
  await flushPromises();
};

describe('SettingsPresetLibrary names, search and summary', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    SettingsPresetsAPI.create.mockResolvedValue({ data: { resources: [] } });
  });

  it('shows the name that will be created and searches by it', async () => {
    SettingsPresetsAPI.get.mockResolvedValue({
      data: {
        items: [
          label('kitchen_check', 'consultar-cocina'),
          label('delivery_issue', 'problema-entrega'),
        ],
      },
    });
    const wrapper = mountLibrary('labels');
    await openLibrary(wrapper);
    expect(wrapper.text()).toContain('consultar-cocina');
    expect(wrapper.text()).not.toContain('Título kitchen_check');
    await wrapper.get('input').setValue('cocina');
    expect(wrapper.findAll('article')).toHaveLength(1);
  });

  it('counts and selects only what the search leaves visible, and hides the shortcut with no results', async () => {
    SettingsPresetsAPI.get.mockResolvedValue({
      data: {
        items: [
          label('kitchen_check', 'consultar-cocina'),
          label('delivery_issue', 'problema-entrega'),
          label('new_food_order', 'pedido-nuevo'),
        ],
      },
    });
    const wrapper = mountLibrary('labels');
    await openLibrary(wrapper);
    await wrapper
      .findAll(
        '[aria-label="Rubro"] [role="tab"], [aria-label="Business type"] [role="tab"]'
      )[1]
      .trigger('click');
    const selectAll = () =>
      wrapper
        .findAll('button')
        .find(b => b.text().startsWith('Seleccionar los'));
    expect(selectAll().text()).toBe('Seleccionar los 3');
    await wrapper.get('input').setValue('entrega');
    expect(selectAll().text()).toBe('Seleccionar los 1');
    await selectAll().trigger('click');
    expect(wrapper.findAll('article button[aria-pressed="true"]')).toHaveLength(
      1
    );
    await wrapper.get('input').setValue('zzz');
    expect(selectAll()).toBeUndefined();
    await wrapper.get('input').setValue('');
    expect(selectAll().text()).toBe('Seleccionar los 3');
    expect(wrapper.findAll('article button[aria-pressed="true"]')).toHaveLength(
      1
    );
  });

  it('says what will be created once per type, and what already exists apart', async () => {
    SettingsPresetsAPI.get.mockResolvedValue({
      data: {
        items: [
          label('kitchen_check', 'consultar-cocina'),
          label('delivery_issue', 'problema-entrega'),
          {
            ...label('table_reservation', 'reserva-mesa'),
            resources: [
              {
                kind: 'labels',
                key: 'table_reservation',
                exists: true,
                existing_name: 'table-reservation',
                attributes: { title: 'reserva-mesa' },
              },
            ],
          },
        ],
      },
    });
    const wrapper = mountLibrary('labels');
    await openLibrary(wrapper);
    await wrapper
      .get('[data-testid="preset-kitchen_check"] button')
      .trigger('click');
    await wrapper
      .get('[data-testid="preset-delivery_issue"] button')
      .trigger('click');
    await wrapper
      .get('[data-testid="preset-table_reservation"] button')
      .trigger('click');
    const text = wrapper.get('details').text();
    expect(text.match(/Se creará: Etiquetas/g)).toHaveLength(1);
    expect(text).toContain('consultar-cocina');
    expect(text).toContain('problema-entrega');
    expect(text).toContain('Ya existen, se reutilizan: Etiquetas');
    expect(text).not.toContain('Se creará\n');
  });

  it('brings the opened summary into view', async () => {
    const scrollIntoView = vi.fn();
    Element.prototype.scrollIntoView = scrollIntoView;
    SettingsPresetsAPI.get.mockResolvedValue({
      data: { items: [label('kitchen_check', 'consultar-cocina')] },
    });
    const wrapper = mountLibrary('labels');
    await openLibrary(wrapper);
    await wrapper
      .get('[data-testid="preset-kitchen_check"] button')
      .trigger('click');
    const details = wrapper.get('details');
    details.element.open = true;
    await details.trigger('toggle');
    await flushPromises();
    expect(scrollIntoView).toHaveBeenCalled();
  });

  it('offers a retry when reloading fails even though data was already loaded', async () => {
    SettingsPresetsAPI.get
      .mockResolvedValueOnce({
        data: { items: [label('kitchen_check', 'consultar-cocina')] },
      })
      .mockRejectedValueOnce({});
    const wrapper = mountLibrary('labels');
    await openLibrary(wrapper);
    await wrapper.find('button').trigger('click');
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toContain('No se pudo cargar');
    expect(wrapper.findAll('[role="alert"] button').map(b => b.text())).toEqual(
      ['Volver a intentar']
    );
  });

  it('only offers details when opening them adds something', async () => {
    const macro = {
      ...label('kitchen_check', 'x'),
      resources: [
        {
          kind: 'labels',
          key: 'kitchen_check',
          exists: false,
          attributes: { title: 'consultar-cocina' },
        },
        {
          kind: 'macros',
          key: 'kitchen_check',
          exists: false,
          attributes: {
            name: 'Cocina',
            actions: [
              { action_name: 'add_private_note', action_params: ['Nota'] },
            ],
          },
        },
      ],
    };
    SettingsPresetsAPI.get.mockResolvedValue({
      data: { items: [label('delivery_issue', 'problema-entrega')] },
    });
    let wrapper = mountLibrary('labels');
    await openLibrary(wrapper);
    expect(wrapper.find('[aria-expanded]').exists()).toBe(false);
    SettingsPresetsAPI.get.mockResolvedValue({ data: { items: [macro] } });
    wrapper = mountLibrary('macros');
    await openLibrary(wrapper);
    expect(wrapper.find('[aria-expanded]').exists()).toBe(true);
    await wrapper.get('[aria-expanded]').trigger('click');
    expect(wrapper.text().match(/Se creará/g) || []).toHaveLength(0);
  });
});

describe('SettingsPresetLibrary label targets', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    SettingsPresetsAPI.create.mockResolvedValue({ data: { resources: [] } });
    SettingsPresetsAPI.get.mockResolvedValue({
      data: {
        items: [
          { ...label('vip_customer', 'cliente-vip'), group: 'general' },
          {
            ...label('price_inquiry', 'consulta-precio'),
            group: 'general',
            target: 'conversation',
          },
          {
            ...label('kitchen_check', 'consultar-cocina'),
            target: 'conversation',
          },
        ],
      },
    });
  });

  it('opens on contacts, keeps selections across targets and activates both together', async () => {
    const wrapper = mountLibrary('labels');
    await openLibrary(wrapper);
    expect(wrapper.findAll('article')).toHaveLength(1);
    expect(wrapper.text()).toContain('Se quedan en todos sus chats.');
    await wrapper
      .get('[data-testid="preset-vip_customer"] button')
      .trigger('click');
    await wrapper
      .get('[aria-label="Destino de la etiqueta"]')
      .findAll('[role="tab"]')[1]
      .trigger('click');
    expect(wrapper.findAll('article')).toHaveLength(2);
    expect(wrapper.text()).toContain('Solo valen para ese chat.');
    await wrapper
      .get('[data-testid="preset-price_inquiry"] button')
      .trigger('click');
    expect(wrapper.get('details summary').text()).toContain('(2)');
    await wrapper
      .get('[aria-label="Destino de la etiqueta"]')
      .findAll('[role="tab"]')[0]
      .trigger('click');
    expect(
      wrapper
        .get('[data-testid="preset-vip_customer"] button')
        .attributes('aria-pressed')
    ).toBe('true');
    await wrapper.get('[data-testid="activate"]').trigger('click');
    await flushPromises();
    expect(SettingsPresetsAPI.create).toHaveBeenCalledWith({
      area: 'labels',
      preset_ids: ['vip_customer', 'price_inquiry'],
    });
  });

  it('searches only the open target and links to matching results in the other one', async () => {
    const wrapper = mountLibrary('labels');
    await openLibrary(wrapper);
    expect(
      wrapper.get('[aria-label="Rubro"]').findAll('[role="tab"]')[1].text()
    ).toBe('Para cualquier negocio');
    await wrapper.get('input').setValue('consulta-precio');
    expect(wrapper.findAll('article')).toHaveLength(0);
    expect(
      wrapper
        .findAll('[role="status"]')
        .map(node => node.text())
        .join(' ')
    ).toContain('Hay resultados');
    await wrapper.get('[role="status"] button').trigger('click');
    expect(wrapper.findAll('article')).toHaveLength(1);
    expect(wrapper.text()).toContain('consulta-precio');
    expect(wrapper.get('input').element.value).toBe('consulta-precio');
    await wrapper.get('input').setValue('no-such-label');
    expect(wrapper.find('[role="status"] button').exists()).toBe(false);
  });
});
