import { computed } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import Edit from '../Edit.vue';
import BlockInspector from '../components/BlockInspector.vue';
import BlockFilters from '../components/BlockFilters.vue';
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
          },
        ],
      },
    })
  );
});
afterEach(() => vi.useRealTimers());

it.each([240, 1000])(
  'updates only the edited block in a panel of %i real Vue cards',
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
      expect(wrapper.findAll('[data-block-id]')).toHaveLength(count);
      expect(wrapper.findAll('article')).toHaveLength(count);
      expect(API.preview).toHaveBeenCalledTimes(count);
      renders.BlockLiveCard.clear();
      renders.PanelBlockCard.clear();
      API.preview.mockClear();
      await wrapper
        .get('[data-testid="block-inspector"] input')
        .setValue('Edited title');
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect([...renders.BlockLiveCard.keys()]).toEqual(['block-0']);
      expect([...renders.PanelBlockCard.keys()]).toEqual(['block-0']);
      expect(API.preview).not.toHaveBeenCalled();
      const title = {
        cards: renders.PanelBlockCard.size,
        renderEvents: [...renders.PanelBlockCard.values()].reduce(
          (sum, value) => sum + value,
          0
        ),
        requests: API.preview.mock.calls.length,
      };
      renders.BlockLiveCard.clear();
      renders.PanelBlockCard.clear();
      const inspector = wrapper.getComponent(BlockInspector);
      const selected = inspector.props('widget');
      inspector.vm.$emit('update:widget', {
        ...selected,
        block: { ...selected.block, calculation: 'resolved_count' },
      });
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect([...renders.BlockLiveCard.keys()]).toEqual(['block-0']);
      expect([...renders.PanelBlockCard.keys()]).toEqual(['block-0']);
      expect(API.preview).toHaveBeenCalledTimes(1);
      const metric = {
        cards: renders.PanelBlockCard.size,
        renderEvents: [...renders.PanelBlockCard.values()].reduce(
          (sum, value) => sum + value,
          0
        ),
        requests: API.preview.mock.calls.length,
      };
      renders.BlockLiveCard.clear();
      renders.PanelBlockCard.clear();
      API.preview.mockClear();
      const filter = wrapper.getComponent(BlockFilters);
      filter.vm.$emit('update:modelValue', {
        ...filter.props('modelValue'),
        date_preset: 'today',
      });
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect(renders.PanelBlockCard.size).toBe(count / 2);
      expect(API.preview).toHaveBeenCalledTimes(count / 2);
      expect(
        [...renders.PanelBlockCard.keys()].every(
          id => Number(id.split('-')[1]) % 2 === 0
        )
      ).toBe(true);
      process.stdout.write(
        'PANEL_RENDER_BENCHMARK ' +
          JSON.stringify({
            count,
            title,
            metric,
            generalFilter: {
              cards: renders.PanelBlockCard.size,
              requests: API.preview.mock.calls.length,
            },
          }) +
          '\n'
      );
      API.preview.mockClear();
      observers[0]([{ isIntersecting: false }]);
      const latest = wrapper.getComponent(BlockInspector).props('widget');
      wrapper.getComponent(BlockInspector).vm.$emit('update:widget', {
        ...latest,
        block: { ...latest.block, calculation: 'conversations_count' },
      });
      await vi.advanceTimersByTimeAsync(450);
      expect(API.preview).not.toHaveBeenCalled();
      observers[0]([{ isIntersecting: true }]);
      await vi.advanceTimersByTimeAsync(450);
      await flushPromises();
      expect(API.preview).toHaveBeenCalledTimes(1);
    } finally {
      wrapper.unmount();
    }
  },
  60000
);

it('refreshes only a changed formula and its dependent block', async () => {
  const root = {
    id: 'root',
    name: 'Root',
    scope: 'metric',
    expression: {
      operator: 'add',
      left: { metric: 'conversations_count' },
      right: { value: 0 },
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
    await flushPromises();
    expect(API.preview).toHaveBeenCalledTimes(3);
    API.preview.mockClear();
    await wrapper.get('[aria-label="Editar cálculo: Root"]').trigger('click');
    const definitions = wrapper
      .getComponent({ name: 'CalculationEditor' })
      .props('definitions');
    wrapper.getComponent({ name: 'CalculationEditor' }).vm.$emit(
      'update:definitions',
      definitions.map(item =>
        item.id === 'root'
          ? { ...item, expression: { ...item.expression, right: { value: 1 } } }
          : item
      )
    );
    await vi.advanceTimersByTimeAsync(450);
    await flushPromises();
    expect(API.preview).toHaveBeenCalledTimes(2);
    expect(
      API.preview.mock.calls
        .map(([payload]) => payload.saved_report_panel.widgets[0].id)
        .sort()
    ).toEqual(['derived', 'root']);
    expect(
      API.preview.mock.calls.flatMap(([payload]) =>
        payload.saved_report_panel.calculations.map(item => item.id)
      )
    ).not.toContain('other');
  } finally {
    wrapper.unmount();
  }
});
