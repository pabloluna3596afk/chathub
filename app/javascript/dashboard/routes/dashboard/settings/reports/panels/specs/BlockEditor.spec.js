import { computed, nextTick } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import es from 'dashboard/i18n/locale/es/report.json';
import Edit from '../Edit.vue';
import API from 'dashboard/api/savedReportPanels';
import workspaceEn from 'dashboard/i18n/locale/en/panelWorkspace.json';
import { newBlock } from '../panelBlocks';

const mocks = vi.hoisted(() => ({ replace: vi.fn(), dispatch: vi.fn() }));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: { value: true } }),
}));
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
  it('saves sheet changes, block moves, sizes and sharing together without losing blocks', async () => {
    const widgets = [newBlock('number'), newBlock('number')].map(
      (widget, index) => ({
        ...widget,
        id: `w${index}`,
        title: `Block ${index}`,
        sheet_id: 'main',
      })
    );
    API.show.mockResolvedValue({
      data: {
        name: 'Operations',
        schema_version: 2,
        timezone: 'UTC',
        date_preset: 'today',
        filters: [],
        lock_version: 0,
        widgets,
        sheets: [
          { id: 'main', name: 'Overview' },
          { id: 'sales', name: 'Sales' },
        ],
        sharing: { mode: 'admins' },
        can_edit: true,
      },
    });
    API.update.mockResolvedValue({ data: { lock_version: 1 } });
    const wrapper = mount(Edit, {
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'en',
            messages: { en: { ...en, ...workspaceEn } },
          }),
        ],
        stubs: {
          PanelCanvas: true,
          BlockInspector: true,
          Icon: true,
          Dialog: true,
          Teleport: true,
        },
      },
    });
    await flushPromises();
    const canvas = wrapper.getComponent({ name: 'PanelCanvas' });
    canvas.vm.$emit('move', 'w0', 'w1');
    canvas.vm.$emit('resize', 'w0', { width: 3, height: 2 });
    wrapper
      .getComponent({ name: 'PanelSharing' })
      .vm.$emit('update', { mode: 'account' });
    const sheets = wrapper.getComponent({ name: 'PanelSheets' });
    sheets.vm.$emit('remove', 'main');
    await nextTick();
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Save panel')
      .trigger('click');
    await flushPromises();
    const saved = API.update.mock.calls[0][1].saved_report_panel;
    expect(saved.sheets).toEqual([{ id: 'sales', name: 'Sales' }]);
    expect(saved.widgets.map(widget => widget.id)).toEqual(['w1', 'w0']);
    expect(saved.widgets.every(widget => widget.sheet_id === 'sales')).toBe(
      true
    );
    expect(saved.widgets[1].layout).toEqual({ width: 3, height: 2 });
    expect(saved.sharing).toEqual({ mode: 'account' });
    wrapper.unmount();
  });

  it('keeps server-provided read-only panels in reader mode with saved execution', async () => {
    API.show.mockResolvedValue({
      data: {
        name: 'Shared',
        schema_version: 2,
        timezone: 'UTC',
        date_preset: 'today',
        filters: [],
        lock_version: 0,
        widgets: [],
        can_edit: false,
      },
    });
    const wrapper = mount(Edit, {
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'en',
            messages: { en: { ...en, ...workspaceEn } },
          }),
        ],
        stubs: { PanelCanvas: true, Icon: true, Dialog: true, Teleport: true },
      },
    });
    await flushPromises();
    expect(wrapper.findAll('aside')).toHaveLength(0);
    expect(
      wrapper
        .findAll('button')
        .some(button =>
          ['Save panel', 'Back to editing', 'Share'].includes(button.text())
        )
    ).toBe(false);
    expect(
      wrapper.getComponent({ name: 'PanelCanvas' }).props('savedPanelId')
    ).toBe('42');
    wrapper.unmount();
  });
  it.each(['removed', 'incompatible operation'])(
    'resets a used calculation and its date when %s',
    async mode => {
      API.show.mockResolvedValue({
        data: {
          name: 'Sales',
          schema_version: 2,
          timezone: 'UTC',
          date_preset: 'today',
          filters: [],
          lock_version: 0,
          calculations: [
            {
              id: 'net',
              name: 'Net',
              scope: 'record',
              expression: {
                operator: 'subtract',
                left: { attribute_id: '1' },
                right: { value: 0 },
              },
            },
          ],
          widgets: [
            {
              id: 'net-block',
              type: 'block',
              title: 'Net',
              filter_scope: 'panel',
              date_basis: 'attribute',
              date_attribute: 'ca:closed_on',
              block: {
                kind: 'number',
                data_source: 'calculated',
                calculation: 'net',
                operation: 'sum',
                auto_title: false,
                color: 'blue',
                format: 'number',
                decimals: 2,
              },
            },
          ],
        },
      });
      API.capabilities.mockResolvedValue({
        data: {
          limits: { widgets: 1000 },
          blocks: {
            attributes: [
              {
                id: '1',
                key: 'amount',
                label: 'Amount',
                type: 'number',
                entity: 'conversation',
                operations: ['sum'],
              },
              {
                id: '2',
                key: 'closed_on',
                label: 'Closed on',
                type: 'date',
                entity: 'conversation',
                operations: ['min'],
                date_axis: true,
              },
              {
                id: '3',
                key: 'rate',
                label: 'Rate',
                type: 'percent',
                entity: 'conversation',
                operations: ['avg'],
              },
            ],
            sources: {},
            groups: [],
          },
        },
      });
      API.update.mockResolvedValue({ data: { lock_version: 1 } });
      const wrapper = mount(Edit, {
        global: {
          plugins: [
            createI18n({ legacy: false, locale: 'en', messages: { en } }),
          ],
          stubs: {
            BlockLiveCard: true,
            BlockInspector: true,
            Icon: true,
            Dialog: true,
            Teleport: true,
          },
        },
      });
      await flushPromises();
      const calculations =
        mode === 'removed'
          ? []
          : [
              {
                id: 'net',
                name: 'Rate',
                scope: 'record',
                expression: {
                  operator: 'multiply',
                  left: { attribute_id: '3' },
                  right: { value: 1 },
                },
              },
            ];
      await wrapper.get('[aria-label="Editar cálculo: Net"]').trigger('click');
      wrapper
        .findComponent({ name: 'CalculationEditor' })
        .vm.$emit('update:definitions', calculations);
      await nextTick();
      await wrapper
        .findAll('button')
        .find(button => button.text() === 'Save panel')
        .trigger('click');
      await flushPromises();
      expect(API.update.mock.calls[0][1].saved_report_panel).toMatchObject({
        calculations,
        widgets: [
          {
            date_basis: 'event',
            date_attribute: '',
            block: { calculation: null, operation: null },
          },
        ],
      });
      wrapper.unmount();
    }
  );
  it('resets an appointment axis when a saved metric changes to another source', async () => {
    const original = {
      id: 'ratio',
      name: 'Ratio',
      scope: 'metric',
      expression: {
        operator: 'divide',
        left: { metric: 'confirmed_count' },
        right: { metric: 'appointments_count' },
      },
    };
    API.show.mockResolvedValue({
      data: {
        name: 'Operations',
        schema_version: 2,
        timezone: 'UTC',
        date_preset: 'today',
        filters: [],
        lock_version: 0,
        calculations: [original],
        widgets: [
          {
            id: 'ratio-block',
            type: 'block',
            title: 'Ratio',
            filter_scope: 'panel',
            date_basis: 'appointment_start',
            block: {
              kind: 'number',
              data_source: 'calculated',
              calculation: 'ratio',
              operation: null,
              auto_title: false,
              color: 'blue',
              format: 'number',
              decimals: 2,
            },
          },
        ],
      },
    });
    API.capabilities.mockResolvedValue({
      data: {
        limits: { widgets: 1000 },
        blocks: {
          attributes: [],
          groups: [],
          sources: {},
          metrics: {
            confirmed_count: 'appointments',
            appointments_count: 'appointments',
            resolved_count: 'conversations',
            conversations_count: 'conversations',
          },
        },
      },
    });
    API.update.mockResolvedValue({ data: { lock_version: 1 } });
    const wrapper = mount(Edit, {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', messages: { en } }),
        ],
        stubs: {
          BlockLiveCard: true,
          BlockInspector: true,
          Icon: true,
          Dialog: true,
          Teleport: true,
        },
      },
    });
    await flushPromises();
    const updated = {
      ...original,
      expression: {
        operator: 'divide',
        left: { metric: 'resolved_count' },
        right: { metric: 'conversations_count' },
      },
    };
    await wrapper.get('[aria-label="Editar cálculo: Ratio"]').trigger('click');
    wrapper
      .findComponent({ name: 'CalculationEditor' })
      .vm.$emit('update:definitions', [updated]);
    await nextTick();
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Save panel')
      .trigger('click');
    await flushPromises();
    expect(
      API.update.mock.calls[0][1].saved_report_panel.widgets[0]
    ).toMatchObject({
      date_basis: 'event',
      date_attribute: '',
      block: { calculation: 'ratio', operation: null },
    });
    wrapper.unmount();
  });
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
        stubs: {
          BlockLiveCard: true,
          Icon: true,
          Dialog: true,
          Teleport: true,
        },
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
        stubs: {
          BlockLiveCard: true,
          Icon: true,
          Dialog: true,
          Teleport: true,
        },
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
      data: {
        limits: { widgets: 1000 },
        blocks: { sources: {}, attributes: [], groups: [] },
      },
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
        stubs: {
          BlockLiveCard: true,
          Icon: true,
          Dialog: true,
          Teleport: true,
        },
      },
    });
    await flushPromises();
    i18n.global.locale.value = 'es';
    await nextTick();
    expect(wrapper.get('h1').text()).toBe('Nuevo panel');
    wrapper.unmount();
  });

  it('shows only the active calculation or block and discards a cancelled draft', async () => {
    API.show.mockResolvedValue({
      data: {
        name: 'Support',
        schema_version: 2,
        timezone: 'UTC',
        date_preset: 'today',
        filters: [],
        calculations: [],
        widgets: [
          {
            id: 'heading',
            type: 'block',
            title: 'Support',
            block: { kind: 'text', auto_title: false },
          },
        ],
        lock_version: 0,
      },
    });
    const wrapper = mount(Edit, {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', messages: { en } }),
        ],
        stubs: {
          BlockLiveCard: true,
          Icon: true,
          Dialog: true,
          Teleport: true,
        },
      },
    });
    await flushPromises();
    expect(wrapper.find('[data-testid="block-inspector"]').exists()).toBe(true);
    await wrapper.get('[aria-label="Añadir cálculo"]').trigger('click');
    expect(wrapper.find('[data-testid="calculation-editor"]').exists()).toBe(
      false
    );
    await wrapper
      .get('[data-menu-popover]')
      .findAll('button')[0]
      .trigger('click');
    expect(wrapper.find('[data-testid="block-inspector"]').exists()).toBe(
      false
    );
    expect(wrapper.findAll('form')).toHaveLength(1);
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Cancelar')
      .trigger('click');
    expect(wrapper.find('[data-testid="block-inspector"]').exists()).toBe(true);
    expect(wrapper.find('[data-testid="calculation-editor"]').exists()).toBe(
      false
    );
    expect(wrapper.find('select').exists()).toBe(false);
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
          Teleport: true,
        },
      },
    });
    await flushPromises();
    expect(wrapper.findComponent({ name: 'BlockInspector' }).exists()).toBe(
      false
    );
    await wrapper.get('[aria-label="Añadir tarjeta"]').trigger('click');
    const menu = wrapper.get('[data-menu-popover]');
    await menu
      .findAll('button')
      .find(button => button.text() === 'Número · Cantidad o dinero')
      .trigger('click');
    expect(
      wrapper.findComponent({ name: 'BlockInspector' }).props('widget').block
        .kind
    ).toBe('number');
    expect(wrapper.findComponent({ name: 'CalculationEditor' }).exists()).toBe(
      false
    );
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
