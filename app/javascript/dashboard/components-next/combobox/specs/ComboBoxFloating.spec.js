import { mount, flushPromises } from '@vue/test-utils';
import ComboBox from '../ComboBox.vue';
import ComboBoxDropdown from '../ComboBoxDropdown.vue';
import TagMultiSelectComboBox from '../TagMultiSelectComboBox.vue';

const options = [
  { value: 'EC', label: 'Ecuador' },
  { value: 'ES', label: 'Spain' },
];

describe('automatic floating ComboBox', () => {
  afterEach(() => {
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });

  it('floats the tag picker and returns keyboard focus after Escape', async () => {
    const host = document.createElement('div');
    host.style.overflow = 'auto';
    document.body.append(host);
    const wrapper = mount(TagMultiSelectComboBox, {
      props: { options },
      attachTo: host,
    });
    try {
      const button = wrapper.get('[aria-haspopup=listbox]');
      await button.trigger('keydown', { key: ' ' });
      await flushPromises();
      const menu = wrapper.getComponent(ComboBoxDropdown);
      expect(host.contains(menu.element)).toBe(false);
      expect(button.attributes('aria-expanded')).toBe('true');
      await menu.trigger('keydown', { key: 'Escape' });
      expect(button.attributes('aria-expanded')).toBe('false');
      expect(document.activeElement).toBe(button.element);
    } finally {
      wrapper.unmount();
      host.remove();
    }
  });

  it.each(['dialog', 'popover'])(
    'uses the nearest %s as native owner for nested pickers',
    async nearest => {
      const outer = document.createElement(
        nearest === 'dialog' ? 'div' : 'dialog'
      );
      const inner = document.createElement(
        nearest === 'dialog' ? 'dialog' : 'div'
      );
      [outer, inner].forEach(node => {
        if (node.tagName === 'DIALOG') node.setAttribute('open', '');
        else {
          node.setAttribute('data-floating-panel', '');
          node.setAttribute('popover', 'manual');
        }
      });
      outer.append(inner);
      document.body.append(outer);
      const parentKey = vi.fn();
      inner.addEventListener('keydown', parentKey);
      const wrapper = mount(ComboBox, { props: { options }, attachTo: inner });
      try {
        await wrapper.get('button').trigger('keydown', { key: 'ArrowDown' });
        await flushPromises();
        const menu = wrapper.getComponent(ComboBoxDropdown);
        expect(menu.element.parentElement).toBe(inner);
        expect(inner.contains(document.activeElement)).toBe(true);
        await menu.trigger('keydown', { key: 'ArrowDown' });
        expect(parentKey).not.toHaveBeenCalled();
        await menu.findAll('[role="option"]')[1].trigger('click');
        await flushPromises();
        expect(wrapper.emitted('update:modelValue')).toEqual([['ES']]);
        expect(document.activeElement).toBe(wrapper.get('button').element);
        expect(outer.isConnected).toBe(true);
      } finally {
        wrapper.unmount();
        outer.remove();
      }
    }
  );

  it('navigates enabled options with arrows, Home and End', async () => {
    const wrapper = mount(ComboBox, {
      props: {
        options: [
          options[0],
          { value: 'off', label: 'Unavailable', disabled: true },
          options[1],
        ],
      },
      attachTo: document.body,
    });
    try {
      await wrapper.get('button').trigger('keydown', { key: 'ArrowDown' });
      const menu = wrapper.getComponent(ComboBoxDropdown);
      const enabled = menu.findAll('[role="option"]:not(:disabled)');
      await menu.trigger('keydown', { key: 'ArrowDown' });
      expect(document.activeElement).toBe(enabled[0].element);
      await enabled[0].trigger('keydown', { key: 'ArrowDown' });
      expect(document.activeElement).toBe(enabled[1].element);
      await enabled[1].trigger('keydown', { key: 'Home' });
      expect(document.activeElement).toBe(enabled[0].element);
      await enabled[0].trigger('keydown', { key: 'End' });
      expect(document.activeElement).toBe(enabled[1].element);
    } finally {
      wrapper.unmount();
    }
  });

  it.each(['hidden', 'auto', 'scroll', 'clip'])(
    'escapes an overflow-%s ancestor without opting in',
    async overflow => {
      const host = document.createElement('div');
      host.style.overflowY = overflow;
      document.body.append(host);
      const wrapper = mount(ComboBox, { props: { options }, attachTo: host });
      try {
        await wrapper.get('button').trigger('click');
        await flushPromises();
        const menu = wrapper.getComponent(ComboBoxDropdown);
        expect(menu.element.parentElement).toBe(document.body);
        expect(host.contains(menu.element)).toBe(false);
        expect(menu.element.style.position).toBe('fixed');
        expect(parseFloat(menu.element.style.maxHeight)).toBeLessThanOrEqual(
          320
        );
        expect(menu.element.contains(document.activeElement)).toBe(true);
      } finally {
        wrapper.unmount();
        host.remove();
      }
    }
  );

  it('keeps a native dialog as owner, opens in the top layer, and consumes only the list Escape', async () => {
    const dialog = document.createElement('dialog');
    dialog.setAttribute('open', '');
    const body = document.createElement('div');
    body.style.overflow = 'auto';
    dialog.append(body);
    document.body.append(dialog);
    const show = vi.fn();
    const hide = vi.fn();
    Object.defineProperties(HTMLElement.prototype, {
      showPopover: { configurable: true, value: show },
      hidePopover: { configurable: true, value: hide },
    });
    const onDialogKey = vi.fn(() => dialog.removeAttribute('open'));
    dialog.addEventListener('keydown', onDialogKey);
    const wrapper = mount(ComboBox, { props: { options }, attachTo: body });
    try {
      await wrapper.get('button').trigger('click');
      await flushPromises();
      const menu = wrapper.getComponent(ComboBoxDropdown);
      expect(menu.element.parentElement).toBe(dialog);
      expect(menu.attributes('popover')).toBe('manual');
      expect(show).toHaveBeenCalledOnce();
      const escape = new KeyboardEvent('keydown', {
        key: 'Escape',
        bubbles: true,
        cancelable: true,
      });
      menu.element.dispatchEvent(escape);
      await flushPromises();
      expect(escape.defaultPrevented).toBe(true);
      expect(onDialogKey).not.toHaveBeenCalled();
      expect(dialog.open).toBe(true);
      expect(wrapper.get('button').attributes('aria-expanded')).toBe('false');
      expect(document.activeElement).toBe(wrapper.get('button').element);
      expect(hide).toHaveBeenCalledOnce();
    } finally {
      wrapper.unmount();
      dialog.remove();
      delete HTMLElement.prototype.showPopover;
      delete HTMLElement.prototype.hidePopover;
    }
  });

  it('remeasures scrolling and uses the active direction on every open', async () => {
    const app = document.createElement('div');
    app.id = 'app';
    app.dir = 'ltr';
    app.style.overflow = 'hidden';
    document.body.append(app);
    let top = 100;
    vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(
      () => ({
        x: 80,
        y: top,
        left: 80,
        right: 280,
        top,
        bottom: top + 40,
        width: 200,
        height: 40,
      })
    );
    const wrapper = mount(ComboBox, { props: { options }, attachTo: app });
    try {
      await wrapper.get('button').trigger('click');
      await flushPromises();
      const menu = wrapper.getComponent(ComboBoxDropdown);
      expect(menu.element.style.left).toBe('80px');
      const firstTop = parseFloat(menu.element.style.top);
      top = 60;
      window.dispatchEvent(new Event('scroll'));
      await vi.waitFor(() =>
        expect(parseFloat(menu.element.style.top)).toBe(firstTop - 40)
      );
      await wrapper.get('button').trigger('click');
      app.dir = 'rtl';
      await wrapper.get('button').trigger('click');
      await flushPromises();
      expect(menu.attributes('dir')).toBe('rtl');
      expect(menu.element.style.left).toBe('');
      expect(parseFloat(menu.element.style.right)).toBe(
        window.innerWidth - 280
      );
    } finally {
      wrapper.unmount();
      app.remove();
    }
  });
});
