import { mount } from '@vue/test-utils';
import { ref, nextTick } from 'vue';
import { useWindowSize, useElementBounding } from '@vueuse/core';
import MenuItemWithSubmenu from './menuItemWithSubmenu.vue';

vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useWindowSize: vi.fn(),
  useElementBounding: vi.fn(),
}));

describe('chat submenu positioning', () => {
  let wrapper;
  let trigger;
  let popup;
  let viewport;
  beforeEach(() => {
    trigger = {
      top: ref(100),
      bottom: ref(126),
      left: ref(100),
      right: ref(300),
    };
    popup = { width: ref(176), height: ref(120) };
    viewport = { width: ref(1440), height: ref(900) };
    useWindowSize.mockReturnValue(viewport);
    useElementBounding
      .mockReset()
      .mockReturnValueOnce(trigger)
      .mockReturnValueOnce(popup);
    wrapper = mount(MenuItemWithSubmenu, {
      attachTo: document.body,
      props: { option: { label: 'Priority', icon: 'flag' } },
      slots: { default: '<button>Normal</button>' },
      global: {
        provide: { polishedConversationMenu: ref(true) },
        stubs: { 'fluent-icon': true },
      },
    });
  });
  afterEach(() => wrapper.unmount());

  it('uses measured dimensions and flips when the popup or trigger changes', async () => {
    await wrapper
      .get('[role="button"]')
      .trigger('keydown', { key: 'ArrowRight' });
    expect(wrapper.get('.submenu').classes()).toContain('left-full');
    expect(wrapper.get('.submenu').classes()).toContain('top-0');
    trigger.left.value = 1100;
    trigger.right.value = 1300;
    trigger.top.value = 700;
    popup.width.value = 350;
    popup.height.value = 240;
    await nextTick();
    expect(wrapper.get('.submenu').classes()).toContain('right-full');
    expect(wrapper.get('.submenu').classes()).toContain('bottom-0');
  });

  it('overlays within a narrow viewport when neither side fits', async () => {
    viewport.width.value = 390;
    trigger.left.value = 23;
    trigger.right.value = 273;
    await wrapper
      .get('[role="button"]')
      .trigger('keydown', { key: 'ArrowRight' });
    expect(wrapper.get('.submenu').classes()).toContain('left-0');
    expect(wrapper.get('.submenu').classes()).toContain('top-full');
    popup.width.value = 358;
    await nextTick();
    expect(wrapper.get('.submenu').classes()).toContain('fixed');
    expect(wrapper.get('.submenu').classes()).toContain('start-4');
  });

  it('closes with ArrowLeft and restores focus to its trigger', async () => {
    const button = wrapper.get('[role="button"]');
    await button.trigger('keydown', { key: 'Enter' });
    expect(button.attributes('aria-expanded')).toBe('true');
    await wrapper
      .get('.submenu button')
      .trigger('keydown', { key: 'ArrowLeft' });
    expect(wrapper.find('.submenu').exists()).toBe(false);
    expect(document.activeElement).toBe(button.element);
  });

  it('does not leave invisible submenu actions in keyboard navigation', async () => {
    expect(wrapper.find('.submenu').exists()).toBe(false);
    await wrapper
      .get('[role="button"]')
      .trigger('pointerenter', { pointerType: 'mouse' });
    expect(wrapper.find('.submenu button').exists()).toBe(true);
    await wrapper.get('[role="button"]').trigger('pointerleave');
    expect(wrapper.find('.submenu').exists()).toBe(false);
  });
});
