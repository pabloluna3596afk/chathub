import { mount, flushPromises } from '@vue/test-utils';
import { h } from 'vue';
import { createStore } from 'vuex';
import DropdownContainer from '../DropdownContainer.vue';

it('floats a legacy menu automatically and consumes Escape without closing its dialog', async () => {
  const dialog = document.createElement('dialog');
  dialog.setAttribute('open', '');
  const host = document.createElement('div');
  host.style.overflow = 'hidden';
  dialog.append(host);
  document.body.append(dialog);
  const onDialogKey = vi.fn();
  dialog.addEventListener('keydown', onDialogKey);
  const wrapper = mount(DropdownContainer, {
    attachTo: host,
    global: {
      plugins: [
        createStore({ getters: { 'accounts/isRTL': () => () => false } }),
      ],
    },
    slots: {
      trigger: ({ toggle }) => h('button', { onClick: toggle }, 'Choose'),
      default: () => h('button', { 'data-floating-test-option': '' }, 'Option'),
    },
  });
  try {
    const trigger = wrapper.get('button');
    await trigger.trigger('click');
    await flushPromises();
    const option = dialog.querySelector('[data-floating-test-option]');
    expect(host.contains(option)).toBe(false);
    option.focus();
    option.dispatchEvent(
      new KeyboardEvent('keydown', {
        key: 'Escape',
        bubbles: true,
        cancelable: true,
      })
    );
    await flushPromises();
    expect(dialog.querySelector('[data-floating-test-option]')).toBeNull();
    expect(onDialogKey).not.toHaveBeenCalled();
    expect(dialog.open).toBe(true);
    expect(document.activeElement).toBe(trigger.element);
  } finally {
    wrapper.unmount();
    dialog.remove();
  }
});
