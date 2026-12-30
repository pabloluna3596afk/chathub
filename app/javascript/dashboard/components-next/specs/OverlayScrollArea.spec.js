import { mount, flushPromises } from '@vue/test-utils';
import OverlayScrollArea from '../OverlayScrollArea.vue';

const mountArea = (props = {}) =>
  mount(OverlayScrollArea, {
    props,
    slots: { default: '<button id="inner">Item</button>' },
  });

describe('OverlayScrollArea', () => {
  beforeEach(() => {
    global.ResizeObserver = vi.fn(function observer() {
      this.observe = vi.fn();
      this.unobserve = vi.fn();
      this.disconnect = vi.fn();
    });
  });

  it('renders the content inside a native, keyboard-scrollable viewport', () => {
    const wrapper = mountArea({ contentClass: 'px-1' });
    const viewport = wrapper.find('[data-overlay-scroll-content]');
    expect(viewport.classes()).toEqual(
      expect.arrayContaining(['overflow-y-auto', 'no-scrollbar'])
    );
    expect(viewport.find('#inner').exists()).toBe(true);
    expect(viewport.find('div').classes()).toContain('px-1');
  });

  it('keeps the rail out of the layout, hidden from assistive tech and the tab order', () => {
    const rail = mountArea().find('[aria-hidden="true"]');
    expect(rail.classes()).toEqual(
      expect.arrayContaining(['absolute', 'pointer-events-none'])
    );
    expect(rail.attributes('focusable')).toBe('false');
    expect(rail.element.tagName.toLowerCase()).toBe('svg');
  });

  it('keeps a single native scroll position and paints the shared SVG while scrolling', async () => {
    const wrapper = mountArea();
    const viewport = wrapper.find('[data-overlay-scroll-content]');
    Object.defineProperties(viewport.element, {
      clientHeight: { value: 100 },
      scrollHeight: { value: 400 },
    });
    await flushPromises();
    viewport.element.scrollTop = 20;
    await viewport.trigger('scroll');
    await flushPromises();
    expect(wrapper.get('[data-overlay-scrollbar]').classes()).toContain(
      'opacity-100'
    );
    expect(wrapper.findAll('[data-overlay-scrollbar]')).toHaveLength(1);
    expect(wrapper.findAll('.overflow-y-scroll')).toHaveLength(0);
  });

  it('draws only the rail for an external scroller and follows its scroll', async () => {
    const target = document.createElement('div');
    Object.defineProperties(target, {
      clientHeight: { value: 100 },
      scrollHeight: { value: 400 },
    });
    document.body.appendChild(target);
    const wrapper = mountArea({ target });
    expect(wrapper.find('[data-overlay-scroll-content]').exists()).toBe(false);
    await flushPromises();
    const rail = wrapper.get('[data-overlay-scrollbar]');
    expect(rail.classes()).toContain('opacity-0');
    target.scrollTop = 20;
    target.dispatchEvent(new Event('scroll'));
    await flushPromises();
    expect(rail.classes()).toContain('opacity-100');
    wrapper.unmount();
    target.remove();
  });
});
