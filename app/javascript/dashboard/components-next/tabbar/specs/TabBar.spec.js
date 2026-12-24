import { mount, flushPromises } from '@vue/test-utils';
import TabBar from '../TabBar.vue';

const OPTION_WIDTH = 60;
const resize = vi.hoisted(() => ({ run: () => {} }));
vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useResizeObserver: (_, callback) => {
    resize.run = callback;
  },
}));

const tabs = [
  { label: 'List' },
  { label: 'Board', count: 3 },
  { label: 'All' },
];
const mountTabs = (props = {}) =>
  mount(TabBar, { attachTo: document.body, props: { tabs, ...props } });

describe('TabBar', () => {
  beforeEach(() => {
    vi.spyOn(HTMLElement.prototype, 'offsetWidth', 'get').mockReturnValue(
      OPTION_WIDTH
    );
    vi.spyOn(HTMLElement.prototype, 'offsetLeft', 'get').mockImplementation(
      function offsetLeft() {
        const buttons = [...this.parentElement.querySelectorAll('button')];
        return 2 + buttons.indexOf(this) * OPTION_WIDTH;
      }
    );
  });

  afterEach(() => vi.restoreAllMocks());

  it('places the first option at once and slides to the next one', async () => {
    const wrapper = mountTabs({ initialActiveTab: 1 });
    const indicator = wrapper.get('[data-tab-indicator]');
    const slides = () => indicator.classes().join(' ').includes('transition-[');

    resize.run();
    await flushPromises();
    expect(indicator.attributes('style')).toContain('translateX(62px)');
    expect(slides()).toBe(false);

    await wrapper.setProps({ initialActiveTab: 2 });
    await flushPromises();
    expect(indicator.attributes('style')).toContain('translateX(122px)');
    expect(slides()).toBe(true);
    expect(indicator.classes()).toContain('motion-reduce:transition-none');

    await indicator.trigger('transitionend');
    expect(slides()).toBe(false);
    wrapper.unmount();
  });

  it('hides the indicator when no option is active', async () => {
    const wrapper = mountTabs({ initialActiveTab: -1 });
    resize.run();
    await flushPromises();
    expect(wrapper.get('[data-tab-indicator]').attributes('style')).toContain(
      'display: none'
    );
    wrapper.unmount();
  });

  it('emits the chosen tab and keeps its counter', async () => {
    const wrapper = mountTabs();
    const buttons = wrapper.findAll('button');
    expect(buttons.map(button => button.text())).toEqual([
      'List',
      'Board (3)',
      'All',
    ]);
    await buttons[1].trigger('click');
    expect(wrapper.emitted('tabChanged')).toEqual([[tabs[1]]]);
    expect(wrapper.attributes('role')).toBeUndefined();
    wrapper.unmount();
  });

  it('moves with the arrows as a tab list', async () => {
    const wrapper = mountTabs({ tabListLabel: 'View' });
    expect(wrapper.attributes('role')).toBe('tablist');
    const buttons = wrapper.findAll('[role="tab"]');
    expect(buttons.map(tab => tab.attributes('aria-selected'))).toEqual([
      'true',
      'false',
      'false',
    ]);
    await buttons[0].trigger('keydown', { key: 'ArrowLeft' });
    expect(wrapper.emitted('tabChanged')).toEqual([[tabs[2]]]);
    expect(document.activeElement).toBe(buttons[2].element);
    wrapper.unmount();
  });

  it('marks the pressed button as a group', () => {
    const wrapper = mountTabs({ groupLabel: 'Per page', initialActiveTab: 1 });
    expect(wrapper.attributes()).toMatchObject({
      role: 'group',
      'aria-label': 'Per page',
    });
    expect(
      wrapper.findAll('button').map(button => button.attributes('aria-pressed'))
    ).toEqual(['false', 'true', 'false']);
    wrapper.unmount();
  });
});
