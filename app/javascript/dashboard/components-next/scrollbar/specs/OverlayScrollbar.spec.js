import { mount, flushPromises } from '@vue/test-utils';
import OverlayScrollbar from '../OverlayScrollbar.vue';

describe('OverlayScrollbar', () => {
  it('drags the native scroller without reserving a layout gutter', async () => {
    const target = document.createElement('div');
    Object.defineProperties(target, {
      clientHeight: { value: 100 },
      scrollHeight: { value: 400 },
    });
    document.body.append(target);
    const wrapper = mount(OverlayScrollbar, {
      attachTo: document.body,
      props: { target },
    });
    try {
      await flushPromises();
      const thumb = wrapper.get('[data-overlay-scrollbar]');
      thumb.element.setPointerCapture = vi.fn();
      expect(thumb.attributes('width')).toBe('6');
      expect(thumb.classes()).toContain('opacity-0');
      thumb.element.dispatchEvent(
        new MouseEvent('pointerdown', { clientY: 10 })
      );
      thumb.element.dispatchEvent(
        new MouseEvent('pointermove', { clientY: 85 })
      );
      await flushPromises();
      expect(target.scrollTop).toBe(300);
      expect(thumb.classes()).toContain('opacity-100');
      await thumb.trigger('pointerup');
      thumb.element.dispatchEvent(
        new MouseEvent('pointermove', { clientY: 90 })
      );
      expect(target.scrollTop).toBe(300);
    } finally {
      wrapper.unmount();
      target.remove();
    }
  });

  it('does not paint a thumb when the content fits', async () => {
    const target = document.createElement('div');
    Object.defineProperties(target, {
      clientHeight: { value: 100 },
      scrollHeight: { value: 100 },
    });
    const wrapper = mount(OverlayScrollbar, { props: { target } });
    try {
      await flushPromises();
      expect(wrapper.find('rect').exists()).toBe(false);
    } finally {
      wrapper.unmount();
    }
  });

  it('keeps the thumb in the visible viewport when its host scrolls with the content', async () => {
    const target = document.createElement('div');
    Object.defineProperties(target, {
      clientHeight: { value: 100 },
      scrollHeight: { value: 400 },
    });
    document.body.append(target);
    const wrapper = mount(OverlayScrollbar, {
      attachTo: target,
      props: { target },
    });
    try {
      vi.spyOn(target, 'getBoundingClientRect').mockReturnValue({
        top: 0,
        left: 0,
        right: 100,
      });
      vi.spyOn(wrapper.element, 'getBoundingClientRect').mockImplementation(
        () => ({ top: -target.scrollTop, left: 0, right: 100 })
      );
      target.scrollTop = 150;
      target.dispatchEvent(new Event('scroll'));
      await flushPromises();
      const thumb = wrapper.get('[data-overlay-scrollbar]');
      expect(Number(thumb.attributes('y')) - target.scrollTop).toBe(37.5);
    } finally {
      wrapper.unmount();
      target.remove();
    }
  });
});
