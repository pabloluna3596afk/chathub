import { mount } from '@vue/test-utils';
import { computed, defineComponent, ref } from 'vue';
import { useRowMotion } from '../useRowMotion';

const motion = vi.hoisted(() => ({ reduced: 'no-preference' }));
vi.mock('@vueuse/core', () => ({
  usePreferredReducedMotion: () => ({
    get value() {
      return motion.reduced;
    },
  }),
}));

const List = defineComponent({
  props: {
    rows: { type: Array, required: true },
    enabled: { type: Boolean, default: true },
  },
  setup(props) {
    const root = ref(null);
    useRowMotion(
      root,
      computed(() => props.rows.map(row => row.id)),
      computed(() => props.enabled)
    );
    return { root };
  },
  template:
    '<div ref="root"><div v-for="row in rows" :key="row.id" :data-row-key="row.id">{{ row.id }}</div></div>',
});

beforeEach(() => {
  motion.reduced = 'no-preference';
});
afterEach(() => {
  vi.restoreAllMocks();
});

it('reads both layouts in batches and animates only rows visible before or after reordering', async () => {
  const operations = [];
  const cancel = vi.fn();
  vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(
    function measure() {
      operations.push('read');
      const index = [...(this.parentElement?.children || [])].indexOf(this);
      const top = this.hasAttribute('data-row-key') ? index * 36 : 0;
      return {
        top,
        bottom: this.hasAttribute('data-row-key') ? top + 36 : 108,
        left: 0,
      };
    }
  );
  const animate = vi.fn(() => {
    operations.push('animate');
    return { cancel };
  });
  vi.stubGlobal('Animation', class {});
  Object.defineProperty(HTMLElement.prototype, 'animate', {
    configurable: true,
    value: animate,
  });
  const rows = Array.from({ length: 10 }, (_, id) => ({ id }));
  const wrapper = mount(List, { props: { rows } });
  await wrapper.setProps({ rows: [...rows].reverse() });
  expect(animate).toHaveBeenCalledTimes(6);
  expect(operations.slice(operations.indexOf('animate'))).not.toContain('read');
  expect(animate.mock.calls[0][1]).toMatchObject({ duration: 200 });
  wrapper.unmount();
  expect(cancel).toHaveBeenCalledTimes(6);
  delete HTMLElement.prototype.animate;
  vi.unstubAllGlobals();
});

it('moves the cells of each visible table row together, using their visual position', async () => {
  const Table = defineComponent({
    props: { rows: { type: Array, required: true } },
    setup(props) {
      const root = ref(null);
      useRowMotion(
        root,
        computed(() => props.rows.map(row => row.id)),
        true
      );
      return { root };
    },
    template:
      '<div ref="root"><table><tbody><tr v-for="row in rows" :key="row.id" :data-row-key="row.id"><td>{{ row.id }}</td><td>Details</td></tr></tbody></table></div>',
  });
  vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(
    function measure() {
      const row = this.closest('tr');
      const top = row ? [...row.parentElement.children].indexOf(row) * 36 : 0;
      return { top, bottom: top + 36, left: 0 };
    }
  );
  const targets = [];
  const animate = vi.fn(function start() {
    targets.push(this.tagName);
    return { cancel: vi.fn() };
  });
  Object.defineProperty(HTMLElement.prototype, 'animate', {
    configurable: true,
    value: animate,
  });
  const rows = [{ id: 1 }, { id: 2 }, { id: 3 }];
  const wrapper = mount(Table, { props: { rows } });
  await wrapper.setProps({ rows: [...rows].reverse() });
  expect(targets).toEqual(['TD', 'TD', 'TD', 'TD']);
  expect(animate.mock.calls[0]).toEqual(animate.mock.calls[1]);
  expect(animate.mock.calls[2]).toEqual(animate.mock.calls[3]);
  wrapper.unmount();
  delete HTMLElement.prototype.animate;
});

it.each([
  { reduced: 'reduce', enabled: true },
  { reduced: 'no-preference', enabled: false },
])(
  'does not measure or animate when motion is disabled: %j',
  async ({ reduced, enabled }) => {
    motion.reduced = reduced;
    const measure = vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect');
    const rows = [{ id: 1 }, { id: 2 }];
    const wrapper = mount(List, { props: { rows, enabled } });
    await wrapper.setProps({ rows: [...rows].reverse() });
    expect(measure).not.toHaveBeenCalled();
    wrapper.unmount();
  }
);
