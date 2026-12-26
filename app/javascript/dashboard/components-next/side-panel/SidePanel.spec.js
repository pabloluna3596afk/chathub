import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import SidePanel from './SidePanel.vue';

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(false),
}));

it('opens a named native modal with description, retains close events and delegates cancel to close', async () => {
  HTMLDialogElement.prototype.showModal = vi.fn(function showModal() {
    this.setAttribute('open', '');
  });
  HTMLDialogElement.prototype.close = vi.fn(function close() {
    this.removeAttribute('open');
  });
  const wrapper = mount(SidePanel, {
    props: { title: 'Edit', description: 'Details' },
    slots: { default: '<input />' },
    global: { stubs: { teleport: true } },
  });
  await wrapper.vm.open();
  await flushPromises();
  const dialog = wrapper.find('dialog');
  expect(dialog.element.showModal).toHaveBeenCalledOnce();
  expect(
    wrapper.find(`[id="${dialog.attributes('aria-labelledby')}"]`).text()
  ).toContain('Edit');
  expect(
    wrapper.find(`[id="${dialog.attributes('aria-describedby')}"]`).text()
  ).toBe('Details');
  await dialog.trigger('cancel');
  expect(dialog.element.close).toHaveBeenCalledOnce();
  expect(wrapper.emitted('close')).toHaveLength(1);
  wrapper.unmount();
});

it('ignores a click that bubbles up after a button closed the panel', async () => {
  HTMLDialogElement.prototype.showModal = vi.fn(function showModal() {
    this.setAttribute('open', '');
  });
  HTMLDialogElement.prototype.close = vi.fn(function close() {
    this.removeAttribute('open');
  });
  const errorHandler = vi.fn();
  const wrapper = mount(SidePanel, {
    props: { title: 'Edit' },
    global: { stubs: { teleport: true }, config: { errorHandler } },
  });
  await wrapper.vm.open();
  const dialog = wrapper.find('dialog').element;

  wrapper.vm.close();
  await flushPromises();
  dialog.dispatchEvent(new MouseEvent('click', { bubbles: true }));

  expect(errorHandler).not.toHaveBeenCalled();
  wrapper.unmount();
});

it('does not trap fixed dropdowns once the panel is open', async () => {
  HTMLDialogElement.prototype.showModal = vi.fn(function showModal() {
    this.setAttribute('open', '');
  });
  const wrapper = mount(SidePanel, {
    props: { title: 'Edit' },
    global: { stubs: { teleport: true, transition: true } },
  });
  await wrapper.vm.open();

  expect(wrapper.find('dialog').classes()).not.toContain(
    'will-change-transform'
  );
  wrapper.unmount();
});

it('uses the full mobile viewport only when requested', async () => {
  HTMLDialogElement.prototype.showModal = vi.fn(function showModal() {
    this.setAttribute('open', '');
  });
  const wrapper = mount(SidePanel, {
    props: { title: 'Details', fullScreenOnMobile: true },
    global: { stubs: { teleport: true } },
  });
  await wrapper.vm.open();

  expect(wrapper.find('dialog').classes()).toContain('max-md:inset-0');
  expect(wrapper.find('dialog').classes()).toContain('max-md:h-dvh');
  expect(wrapper.find('dialog').classes()).toContain('max-md:w-full');

  wrapper.unmount();
});

it('keeps the board usable in non-modal mode and closes the menu before the panel', async () => {
  HTMLDialogElement.prototype.show = vi.fn(function show() {
    this.setAttribute('open', '');
  });
  HTMLDialogElement.prototype.close = vi.fn(function close() {
    this.removeAttribute('open');
  });
  const wrapper = mount(SidePanel, {
    props: { title: 'Sale', modal: false },
    global: { stubs: { teleport: true, transition: true } },
  });
  await wrapper.vm.open();
  expect(wrapper.get('dialog').element.show).toHaveBeenCalledOnce();
  expect(document.body.style.overflow).not.toBe('hidden');
  const menu = document.createElement('div');
  menu.setAttribute('data-menu-popover', '');
  document.body.appendChild(menu);
  document.dispatchEvent(
    new KeyboardEvent('keydown', {
      key: 'Escape',
      bubbles: true,
      cancelable: true,
    })
  );
  expect(wrapper.emitted('close')).toBeUndefined();
  menu.remove();
  document.dispatchEvent(
    new KeyboardEvent('keydown', {
      key: 'Escape',
      bubbles: true,
      cancelable: true,
    })
  );
  await flushPromises();
  expect(wrapper.emitted('close')).toHaveLength(1);
  wrapper.unmount();
});

it.each(
  [true, false].flatMap(modal =>
    ['close button', 'Escape', 'backdrop'].map(exit => ({ modal, exit }))
  )
)(
  'waits for approval before closing via $exit with modal=$modal',
  async ({ modal, exit }) => {
    HTMLDialogElement.prototype.showModal = vi.fn(function showModal() {
      this.setAttribute('open', '');
    });
    HTMLDialogElement.prototype.show = vi.fn(function show() {
      this.setAttribute('open', '');
    });
    HTMLDialogElement.prototype.close = vi.fn(function close() {
      this.removeAttribute('open');
    });
    const beforeClose = vi.fn().mockResolvedValue(false);
    const wrapper = mount(SidePanel, {
      props: { title: 'Edit', beforeClose, modal },
      global: { stubs: { teleport: true } },
    });
    await wrapper.vm.open();
    const dismiss = async () => {
      if (exit === 'close button') await wrapper.get('button').trigger('click');
      if (exit === 'Escape') {
        if (modal) await wrapper.get('dialog').trigger('cancel');
        else
          document.dispatchEvent(
            new KeyboardEvent('keydown', {
              key: 'Escape',
              bubbles: true,
              cancelable: true,
            })
          );
      }
      if (exit === 'backdrop')
        await wrapper.get('dialog').trigger('click', { clientX: -1 });
      await flushPromises();
    };
    await dismiss();
    expect(beforeClose).toHaveBeenCalledOnce();
    expect(wrapper.find('dialog').exists()).toBe(true);
    expect(wrapper.emitted('close')).toBeUndefined();
    beforeClose.mockResolvedValue(true);
    await dismiss();
    expect(wrapper.emitted('close')).toHaveLength(1);
    wrapper.unmount();
  }
);
