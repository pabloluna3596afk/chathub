import { flushPromises, shallowMount } from '@vue/test-utils';
import FlowCanvas from './FlowCanvas.vue';

vi.mock('@vue-flow/core', () => ({
  MarkerType: { ArrowClosed: 'arrowclosed' },
  VueFlow: { props: ['nodes', 'edges'], template: '<div />' },
  useVueFlow: () => ({
    fitView: vi.fn(),
    setViewport: vi.fn(),
    getViewport: () => ({ x: 0, y: 0, zoom: 1 }),
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

describe('adding a flow step to a manually arranged canvas', () => {
  it.each([0, 3])(
    'keeps saved nodes and places the new step clear of a node with %i buttons',
    async buttonCount => {
      const steps = [
        {
          id: 'first',
          actions: [],
          buttons: Array.from({ length: buttonCount }, (_, i) => ({
            title: `Button ${i}`,
          })),
          branches: {},
        },
        { id: 'second', actions: [], buttons: [], branches: {} },
      ];
      const options = {
        props: { steps },
        global: { mocks: { $t: key => key } },
      };
      const initial = shallowMount(FlowCanvas, options);
      await flushPromises();
      const suggested = initial.emitted('update:layoutPositions')[0][0];
      initial.unmount();
      const saved = { first: suggested.second };
      const wrapper = shallowMount(FlowCanvas, {
        ...options,
        props: { steps, layoutPositions: saved },
      });
      await flushPromises();
      const placed = wrapper.emitted('update:layoutPositions')[0][0];
      expect(placed.first).toEqual(saved.first);
      const firstHeight = 72 + buttonCount * 28;
      const overlaps =
        placed.first.x < placed.second.x + 200 &&
        placed.first.x + 200 > placed.second.x &&
        placed.first.y < placed.second.y + 72 &&
        placed.first.y + firstHeight > placed.second.y;
      expect(overlaps).toBe(false);
      wrapper.unmount();
    }
  );
});
