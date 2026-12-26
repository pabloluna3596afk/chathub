import { mount } from '@vue/test-utils';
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
      expect.arrayContaining(['absolute', 'end-0', 'w-1.5', 'opacity-0'])
    );
    expect(rail.attributes('tabindex')).toBe('-1');
  });

  it('shows the rail while scrolling and mirrors the position both ways', async () => {
    const wrapper = mountArea();
    const viewport = wrapper.find('[data-overlay-scroll-content]');
    const rail = wrapper.find('[aria-hidden="true"]');
    viewport.element.scrollTop = 20;
    await viewport.trigger('scroll');
    expect(rail.classes()).toContain('opacity-100');
    expect(rail.element.scrollTop).toBe(viewport.element.scrollTop);
  });

  it('draws only the rail for an external scroller and follows its scroll', async () => {
    const target = document.createElement('div');
    document.body.appendChild(target);
    const wrapper = mountArea({ target });
    expect(wrapper.find('[data-overlay-scroll-content]').exists()).toBe(false);
    const rail = wrapper.find('[aria-hidden="true"]');
    expect(rail.classes()).toContain('opacity-0');
    target.scrollTop = 0;
    target.dispatchEvent(new Event('scroll'));
    await wrapper.vm.$nextTick();
    expect(rail.classes()).toContain('opacity-100');
    wrapper.unmount();
    target.remove();
  });
});
