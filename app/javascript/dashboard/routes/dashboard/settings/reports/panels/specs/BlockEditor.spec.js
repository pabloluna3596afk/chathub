import { computed, nextTick, defineComponent, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import Edit from '../Edit.vue';
import API from 'dashboard/api/savedReportPanels';
import workspaceEn from 'dashboard/i18n/locale/en/panelWorkspace.json';
import { newBlock } from '../panelBlocks';

const mocks = vi.hoisted(() => ({
  replace: vi.fn(),
  dispatch: vi.fn(),
  leave: null,
  route: { params: { id: '42' }, query: { edit: '1' } },
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: { value: true } }),
}));
vi.mock('vue-router', () => ({
  onBeforeRouteLeave: guard => {
    mocks.leave = guard;
  },
  useRoute: () => mocks.route,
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
    accountScopedRoute: (name, params, query) => ({ name, params, query }),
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

const DialogStub = defineComponent({
  setup(_, { expose }) {
    const shown = ref(false);
    expose({
      open: () => {
        shown.value = true;
      },
      close: () => {
        shown.value = false;
      },
    });
    return { shown };
  },
  template: '<div v-if="shown"><slot /></div>',
});
const widget = () => ({
  ...newBlock('number'),
  block: {
    ...newBlock('number').block,
    data_source: 'conversations',
    calculation: 'conversations_count',
    auto_title: false,
  },
});
const mountEditor = props =>
  mount(Edit, {
    props,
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
        Dialog: DialogStub,
        Teleport: true,
      },
    },
  });
const headerButton = (wrapper, label) =>
  wrapper.findAll('header button').find(item => item.text() === label);
beforeEach(() => {
  vi.useFakeTimers();
  vi.clearAllMocks();
  mocks.route.query = { edit: '1' };
  API.capabilities.mockResolvedValue({
    data: {
      limits: { widgets: 1000 },
      blocks: {
        sources: {
          conversations: [
            'conversations_count',
            'resolved_count',
            'resolved_percent',
          ],
          contacts: ['contacts_count'],
          messages: ['incoming_messages_count', 'outgoing_messages_count'],
        },
        attributes: [],
        groups: ['day', 'agent', 'channel'],
      },
    },
  });
  API.show.mockResolvedValue({
    data: {
      name: 'Operations',
      schema_version: 2,
      timezone: 'UTC',
      date_preset: 'today',
      filters: [],
      widgets: [widget(), widget()],
      lock_version: 0,
      can_edit: true,
    },
  });
  API.update.mockResolvedValue({ data: { lock_version: 1 } });
  API.create.mockResolvedValue({ data: { id: 12, lock_version: 0 } });
});
afterEach(() => vi.useRealTimers());
describe('unified panel editor', () => {
  it('autosaves a flat reorder and resize, and persists undo with the next lock version', async () => {
    const wrapper = mountEditor();
    await flushPromises();
    const canvas = wrapper.getComponent({ name: 'PanelCanvas' });
    const ids = canvas.props('widgets').map(item => item.id);
    canvas.vm.$emit('reorder', [...ids].reverse());
    await nextTick();
    canvas.vm.$emit('resize', ids[0], { width: 3, height: 2 });
    await vi.advanceTimersByTimeAsync(650);
    await flushPromises();
    const saved = API.update.mock.calls[0][1];
    expect(saved.expected_lock_version).toBe(0);
    expect(saved.saved_report_panel.widgets.map(item => item.id)).toEqual(
      [...ids].reverse()
    );
    expect(saved.saved_report_panel.widgets[1].layout).toEqual({
      width: 3,
      height: 2,
    });
    expect(saved.saved_report_panel).not.toHaveProperty('sheets');
    expect(
      saved.saved_report_panel.widgets.every(item => !('sheet_id' in item))
    ).toBe(true);
    await headerButton(wrapper, 'Undo').trigger('click');
    await vi.advanceTimersByTimeAsync(650);
    expect(API.update.mock.calls.at(-1)[1].expected_lock_version).toBe(1);
    wrapper.unmount();
  });
  it('opens to be read and edits only after the administrator asks for it', async () => {
    mocks.route.query = {};
    const wrapper = mountEditor();
    await flushPromises();
    const canvas = () => wrapper.getComponent({ name: 'PanelCanvas' });
    expect(canvas().props()).toMatchObject({
      editing: false,
      savedPanelId: '42',
    });
    expect(headerButton(wrapper, 'Add data')).toBeUndefined();
    expect(wrapper.find('header [role="status"]').exists()).toBe(false);

    await headerButton(wrapper, 'Edit').trigger('click');
    expect(canvas().props('editing')).toBe(true);
    expect(wrapper.get('header [role="status"]').text()).toBe('Editing');
    expect(headerButton(wrapper, 'Undo')).toBeUndefined();

    canvas().vm.$emit('reorder', [
      ...canvas()
        .props('widgets')
        .map(item => item.id)
        .reverse(),
    ]);
    await nextTick();
    expect(headerButton(wrapper, 'Undo')).toBeDefined();
    await headerButton(wrapper, 'Done').trigger('click');
    await flushPromises();
    expect(API.update).toHaveBeenCalledTimes(1);
    expect(canvas().props('editing')).toBe(false);
    wrapper.unmount();
  });
  it('stays in editing when the last change cannot be saved', async () => {
    const wrapper = mountEditor();
    await flushPromises();
    API.update.mockRejectedValue({ response: { status: 500 } });
    const canvas = wrapper.getComponent({ name: 'PanelCanvas' });
    canvas.vm.$emit('resize', canvas.props('widgets')[0].id, {
      width: 3,
      height: 2,
    });
    await nextTick();
    await headerButton(wrapper, 'Done').trigger('click');
    await flushPromises();
    expect(wrapper.getComponent({ name: 'PanelCanvas' }).props('editing')).toBe(
      true
    );
    wrapper.unmount();
  });
  it('keeps readers on saved execution with no mutation controls', async () => {
    const data = (await API.show()).data;
    API.show.mockResolvedValue({ data: { ...data, can_edit: false } });
    const wrapper = mountEditor();
    await flushPromises();
    const canvas = wrapper.getComponent({ name: 'PanelCanvas' });
    expect(canvas.props('editing')).toBe(false);
    expect(canvas.props('savedPanelId')).toBe('42');
    expect(wrapper.findComponent({ name: 'PanelSharing' }).exists()).toBe(
      false
    );
    await vi.advanceTimersByTimeAsync(1000);
    expect(API.update).not.toHaveBeenCalled();
    wrapper.unmount();
  });
  it('asks before leaving with changes that cannot be saved instead of trapping the user', async () => {
    const wrapper = mountEditor();
    await flushPromises();
    API.update.mockRejectedValue({ response: { status: 500 } });
    const canvas = wrapper.getComponent({ name: 'PanelCanvas' });
    canvas.vm.$emit('reorder', [
      ...canvas
        .props('widgets')
        .map(item => item.id)
        .reverse(),
    ]);
    await flushPromises();
    const dialog = () =>
      wrapper
        .findAllComponents(DialogStub)
        .find(item => item.attributes('title') === 'Leave without saving?');
    const stay = mocks.leave();
    await flushPromises();
    dialog().vm.$emit('close');
    expect(await stay).toBe(false);
    const leave = mocks.leave();
    await flushPromises();
    dialog().vm.$emit('confirm');
    expect(await leave).toBe(true);
    wrapper.unmount();
  });
  it('also asks when sharing failed to save while only reading', async () => {
    mocks.route.query = {};
    const wrapper = mountEditor();
    await flushPromises();
    API.update.mockRejectedValue({ response: { status: 500 } });
    wrapper
      .getComponent({ name: 'PanelSharing' })
      .vm.$emit('update', { mode: 'account' });
    await flushPromises();
    const leave = mocks.leave();
    await flushPromises();
    wrapper
      .findAllComponents(DialogStub)
      .find(item => item.attributes('title') === 'Leave without saving?')
      .vm.$emit('confirm');
    expect(await leave).toBe(true);
    wrapper.unmount();
  });
  it('renames in place: Escape cancels, an empty name is ignored and Enter saves', async () => {
    const wrapper = mountEditor();
    await flushPromises();
    const start = async value => {
      await wrapper.get('[aria-label="Rename panel"]').trigger('click');
      expect(wrapper.find('header label').exists()).toBe(false);
      // A negative margin would cover the back arrow.
      expect(wrapper.find('header [class*="-ms-"]').exists()).toBe(false);
      await wrapper.get('header input').setValue(value);
      return wrapper.get('header input');
    };
    await (await start('Discarded')).trigger('keydown', { key: 'Escape' });
    expect(wrapper.get('h1').text()).toBe('Operations');
    await (await start('  ')).trigger('blur');
    expect(wrapper.get('h1').text()).toBe('Operations');
    await vi.advanceTimersByTimeAsync(1000);
    expect(API.update).not.toHaveBeenCalled();
    await (await start('Sales')).trigger('keydown', { key: 'Enter' });
    expect(wrapper.get('h1').text()).toBe('Sales');
    await vi.advanceTimersByTimeAsync(650);
    expect(API.update.mock.calls[0][1].saved_report_panel.name).toBe('Sales');
    wrapper.unmount();
  });
  it('creates nine complete cards and opens the canonical unified view', async () => {
    const wrapper = mountEditor({ isNew: true });
    await flushPromises();
    const saved = API.create.mock.calls[0][0].saved_report_panel;
    expect(saved.widgets).toHaveLength(9);
    expect(await mocks.leave()).toBe(true);
    expect(
      saved.widgets.every(
        item => item.block.data_source && item.block.calculation
      )
    ).toBe(true);
    expect(saved).not.toHaveProperty('sheets');
    expect(mocks.replace).toHaveBeenCalledWith({
      name: 'report_panels_show',
      params: { id: 12 },
      query: { edit: 1 },
    });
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
            PanelCanvas: true,
            BlockInspector: true,
            Icon: true,
            Dialog: DialogStub,
            Teleport: true,
          },
        },
      });
      await flushPromises();
      const canvas = wrapper.getComponent({ name: 'PanelCanvas' });
      canvas.vm.$emit('edit', canvas.props('widgets')[0]);
      await nextTick();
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
      await wrapper
        .findAll('button')
        .find(button => ['Net', 'Ratio'].includes(button.text()))
        .trigger('click');
      wrapper
        .findComponent({ name: 'CalculationEditor' })
        .vm.$emit('update:definitions', calculations);
      await nextTick();
      await vi.advanceTimersByTimeAsync(650);
      await flushPromises();
      expect({
        calculations: wrapper
          .getComponent({ name: 'PanelCanvas' })
          .props('calculations')
          ? calculations
          : [],
        widgets: wrapper.getComponent({ name: 'PanelCanvas' }).props('widgets'),
      }).toMatchObject({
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
          PanelCanvas: true,
          BlockInspector: true,
          Icon: true,
          Dialog: DialogStub,
          Teleport: true,
        },
      },
    });
    await flushPromises();
    const canvas = wrapper.getComponent({ name: 'PanelCanvas' });
    canvas.vm.$emit('edit', canvas.props('widgets')[0]);
    await nextTick();
    const updated = {
      ...original,
      expression: {
        operator: 'divide',
        left: { metric: 'resolved_count' },
        right: { metric: 'conversations_count' },
      },
    };
    await wrapper
      .findAll('button')
      .find(button => ['Net', 'Ratio'].includes(button.text()))
      .trigger('click');
    wrapper
      .findComponent({ name: 'CalculationEditor' })
      .vm.$emit('update:definitions', [updated]);
    await nextTick();
    await vi.advanceTimersByTimeAsync(650);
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
});
