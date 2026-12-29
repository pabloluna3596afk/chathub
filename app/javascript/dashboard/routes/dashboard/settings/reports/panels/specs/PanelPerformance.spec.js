import { computed } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import Edit from '../Edit.vue';
import BlockInspector from '../components/BlockInspector.vue';
import BlockFilters from '../components/BlockFilters.vue';
import PanelSelect from '../components/PanelSelect.vue';
import API from 'dashboard/api/savedReportPanels';
import { newBlock } from '../panelBlocks';

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { id: '42' } }),
  useRouter: () => ({ replace: vi.fn(), push: vi.fn() }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn().mockResolvedValue() }),
  useMapGetter: () => computed(() => []),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountTimezone: computed(() => 'UTC'),
    currentAccount: computed(() => ({ reporting_timezone: 'UTC' })),
    accountScopedRoute: vi.fn(),
  }),
}));
vi.mock('dashboard/composables/useContactOwner', () => ({
  useContactOwner: () => ({ contactOwnerEnabled: computed(() => true) }),
}));
const observers = vi.hoisted(() => []);
vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useIntersectionObserver: (_element, callback) => {
    observers.push(callback);
    callback([{ isIntersecting: true }]);
    return { stop: vi.fn() };
  },
}));
vi.mock('dashboard/api/savedReportPanels', () => ({
  default: { capabilities: vi.fn(), show: vi.fn(), preview: vi.fn() },
}));

beforeEach(() => {
  vi.useFakeTimers();
  observers.length = 0;
  API.capabilities.mockResolvedValue({
    data: {
      limits: { widgets: 1000 },
      blocks: {
        sources: { conversations: ['conversations_count', 'resolved_count'] },
        attributes: [],
        metrics: {
          conversations_count: 'conversations',
          resolved_count: 'conversations',
        },
        groups: ['day'],
      },
    },
  });
  API.preview.mockReset().mockImplementation(payload =>
    Promise.resolve({
      data: {
        widgets: [
          {
            id: payload.saved_report_panel.widgets[0].id,
            state: 'ready',
            value: 12,
            points: [],
            unit: 'number',
            context: { since: 1797051600, until: 1797656399, timezone: 'UTC' },
          },
        ],
      },
    })
  );
});
afterEach(() => vi.useRealTimers());

it.each([240, 1000])(
  'mounts one selected preview while editing %i saved blocks',
  async count => {
    const widgets = Array.from({ length: count }, (_, index) => ({
      ...newBlock('number'),
      id: `block-${index}`,
      title: `Block ${index}`,
      ...(index % 2
        ? { filter_scope: 'custom', filters: [], date_preset: 'last_month' }
        : {}),
      block: {
        ...newBlock('number').block,
        data_source: 'conversations',
        calculation: 'conversations_count',
        auto_title: false,
      },
    }));
    API.show.mockResolvedValue({
      data: {
        schema_version: 2,
        timezone: 'UTC',
        name: 'Synthetic performance panel',
        filters: [],
        date_preset: 'this_month',
        widgets,
        calculations: [],
        lock_version: 0,
      },
    });
    const renders = { BlockLiveCard: new Map(), PanelBlockCard: new Map() };
    const wrapper = mount(Edit, {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', messages: { en } }),
        ],
        stubs: { Icon: true, Dialog: true, Spinner: true, Teleport: true },
        mixins: [
          {
            beforeUpdate() {
              const counts = renders[Reflect.get(this.$options, '__name')];
              if (counts)
                counts.set(
                  this.$props.widget.id,
                  (counts.get(this.$props.widget.id) || 0) + 1
                );
            },
          },
        ],
      },
    });
    try {
      await flushPromises();
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect(wrapper.findAll('[data-block-id]')).toHaveLength(1);
      expect(wrapper.findAll('article')).toHaveLength(1);
      expect(API.preview).toHaveBeenCalledTimes(1);
      expect(wrapper.get('[data-testid="panel-date-range"]').text()).toContain(
        'Dec 12, 2026 \u2013 Dec 19, 2026'
      );
      renders.PanelBlockCard.clear();
      API.preview.mockClear();
      await wrapper
        .get('[data-testid="block-inspector"] input')
        .setValue('Edited title');
      await vi.advanceTimersByTimeAsync(450);
      expect([...renders.PanelBlockCard.keys()]).toEqual(['block-0']);
      expect(API.preview).not.toHaveBeenCalled();
      const title = {
        cards: renders.PanelBlockCard.size,
        requests: API.preview.mock.calls.length,
      };
      renders.PanelBlockCard.clear();
      const inspector = wrapper.getComponent(BlockInspector);
      const active = inspector.props('widget');
      inspector.vm.$emit('update:widget', {
        ...active,
        block: { ...active.block, calculation: 'resolved_count' },
      });
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect([...renders.PanelBlockCard.keys()]).toEqual(['block-0']);
      expect(API.preview).toHaveBeenCalledTimes(1);
      const metric = {
        cards: renders.PanelBlockCard.size,
        requests: API.preview.mock.calls.length,
      };
      API.preview.mockClear();
      wrapper
        .get('[data-testid="mobile-panel-navigation"]')
        .getComponent(PanelSelect)
        .vm.$emit('update:modelValue', `card:block-${count - 1}`);
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect(wrapper.findAll('[data-block-id]')).toHaveLength(1);
      expect(wrapper.get('[data-block-id]').attributes('data-block-id')).toBe(
        `block-${count - 1}`
      );
      expect(API.preview).toHaveBeenCalledTimes(1);
      API.preview.mockClear();
      const filter = wrapper.getComponent(BlockFilters);
      filter.vm.$emit('update:modelValue', {
        ...filter.props('modelValue'),
        date_preset: 'today',
      });
      await vi.advanceTimersByTimeAsync(450);
      expect(API.preview).not.toHaveBeenCalled();
      await wrapper
        .get('aside[aria-label="Tarjetas"]')
        .findAll('button[aria-pressed]')[0]
        .trigger('click');
      await vi.advanceTimersByTimeAsync(450);
      API.preview.mockClear();
      filter.vm.$emit('update:modelValue', {
        ...filter.props('modelValue'),
        date_preset: 'last_7_days',
      });
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect(API.preview).toHaveBeenCalledTimes(1);
      expect(wrapper.findAll('[data-block-id]')).toHaveLength(1);
      await wrapper
        .findAll('button')
        .find(button => button.text() === 'View as reader')
        .trigger('click');
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect(wrapper.findAll('[data-block-id]')).toHaveLength(count);
      expect(wrapper.findAll('article')).toHaveLength(count);
      await wrapper
        .findAll('button')
        .find(button => button.text() === 'Back to editing')
        .trigger('click');
      await flushPromises();
      expect(wrapper.findAll('[data-block-id]')).toHaveLength(1);
      expect(wrapper.findAll('article')).toHaveLength(1);
      process.stdout.write(
        'PANEL_SINGLE_PREVIEW ' +
          JSON.stringify({
            saved: count,
            editorMounted: 1,
            afterSelection: 1,
            readerBlocks: count,
            afterReturn: 1,
            title,
            metric,
          }) +
          '\n'
      );
    } finally {
      wrapper.unmount();
    }
  },
  60000
);

it('keeps only the selected calculation preview and then loads a dependent block on selection', async () => {
  const root = {
    id: 'root',
    name: 'Root',
    scope: 'metric',
    expression: {
      operator: 'divide',
      left: { metric: 'conversations_count' },
      right: { value: 2 },
    },
  };
  const derived = {
    id: 'derived',
    name: 'Derived',
    scope: 'metric',
    expression: {
      operator: 'multiply',
      left: { ref: 'root' },
      right: { value: 2 },
    },
  };
  const other = { ...root, id: 'other', name: 'Other' };
  API.show.mockResolvedValue({
    data: {
      schema_version: 2,
      timezone: 'UTC',
      name: 'Dependencies',
      filters: [],
      date_preset: 'this_month',
      lock_version: 0,
      calculations: [root, derived, other],
      widgets: ['root', 'derived', 'other'].map(id => ({
        ...newBlock('number'),
        id,
        title: id,
        block: {
          ...newBlock('number').block,
          data_source: 'calculated',
          calculation: id,
          auto_title: false,
        },
      })),
    },
  });
  const wrapper = mount(Edit, {
    global: {
      plugins: [createI18n({ legacy: false, locale: 'en', messages: { en } })],
      stubs: { Icon: true, Dialog: true, Spinner: true, Teleport: true },
    },
  });
  try {
    await flushPromises();
    await vi.advanceTimersByTimeAsync(450);
    expect(API.preview).toHaveBeenCalledTimes(1);
    expect(wrapper.get('[data-testid="card-value-type"]').text()).toBe(
      'Razón (sin unidad)'
    );
    await wrapper.get('[aria-label="Editar cálculo: Root"]').trigger('click');
    await vi.advanceTimersByTimeAsync(450);
    await flushPromises();
    expect(wrapper.findAll('[data-block-id]')).toHaveLength(1);
    expect(wrapper.get('[data-block-id]').attributes('data-block-id')).toBe(
      'calculation-root'
    );
    wrapper.getComponent({ name: 'BlockLiveCard' }).vm.$emit('select');
    await flushPromises();
    expect(wrapper.findComponent({ name: 'CalculationEditor' }).exists()).toBe(
      true
    );
    expect(wrapper.findAll('[data-block-id]')).toHaveLength(1);
    API.preview.mockClear();
    const editor = wrapper.getComponent({ name: 'CalculationEditor' });
    const changed = {
      ...root,
      expression: { ...root.expression, right: { value: 1 } },
    };
    editor.vm.$emit('update:draft', changed);
    editor.vm.$emit(
      'update:definitions',
      editor
        .props('definitions')
        .map(item => (item.id === 'root' ? changed : item))
    );
    editor.vm.$emit('saved', changed);
    await vi.advanceTimersByTimeAsync(450);
    await flushPromises();
    expect(API.preview).toHaveBeenCalledTimes(1);
    expect(API.preview.mock.calls[0][0].saved_report_panel.widgets[0].id).toBe(
      'calculation-root'
    );
    API.preview.mockClear();
    await wrapper
      .get('aside[aria-label="Tarjetas"]')
      .findAll('button')
      .find(button => button.text().startsWith('derived'))
      .trigger('click');
    await vi.advanceTimersByTimeAsync(450);
    await flushPromises();
    expect(wrapper.findAll('[data-block-id]')).toHaveLength(1);
    expect(API.preview).toHaveBeenCalledTimes(1);
    expect(
      API.preview.mock.calls[0][0].saved_report_panel.calculations
        .map(item => item.id)
        .sort()
    ).toEqual(['derived', 'root']);
  } finally {
    wrapper.unmount();
  }
});
