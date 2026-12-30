import { mount, flushPromises } from '@vue/test-utils';
import { markRaw, ref } from 'vue';
import { createStore } from 'vuex';
import SingleSelect from '../SingleSelect.vue';
import MultiSelect from '../MultiSelect.vue';
import FilterSelect from '../FilterSelect.vue';
import DropdownBody from '../../../dropdown-menu/base/DropdownBody.vue';
import DropdownItem from '../../../dropdown-menu/base/DropdownItem.vue';
import Dialog from '../../../dialog/Dialog.vue';
import ComboBox from '../../../combobox/ComboBox.vue';
import SearchInput from '../../../input/SearchInput.vue';

it.each([
  ['single', SingleSelect, null, 2, { id: 2, name: 'Billing' }],
  ['multiple', MultiSelect, [], [2], [{ id: 2, name: 'Billing' }]],
])(
  'preserves the macro %s value contract through the shared picker',
  async (name, component, initial, value, expected) => {
    const wrapper = mount(component, {
      props: {
        compact: true,
        modelValue: initial,
        options: [
          { id: 2, name: 'Billing', icon: markRaw({ render: () => null }) },
        ],
      },
      global: { stubs: { ComboBox: true } },
    });
    const picker = wrapper.getComponent(ComboBox);
    expect(picker.props()).toMatchObject({ chatMenu: true, teleport: true });
    picker.vm.$emit('update:modelValue', value);
    expect(wrapper.emitted('update:modelValue')[0][0]).toEqual(expected);
    expect(() =>
      JSON.stringify(wrapper.emitted('update:modelValue')[0][0])
    ).not.toThrow();
    wrapper.unmount();
  }
);

it.each([
  [
    'single',
    SingleSelect,
    {},
    [{ id: 1, name: 'One' }],
    { id: 1, name: 'One' },
  ],
  [
    'multiple',
    MultiSelect,
    [],
    [{ id: 1, name: 'One' }],
    [{ id: 1, name: 'One' }],
  ],
  ['filter', FilterSelect, 0, [{ value: 1, label: 'One' }], 1],
])(
  'keeps %s selection and Escape usable without submitting its form',
  async (name, component, initial, options, expected) => {
    const submit = vi.fn();
    const selection = ref(initial);
    const wrapper = mount(
      {
        setup: () => ({
          component: markRaw(component),
          selection,
          options,
          submit,
        }),
        template: `<form @submit.prevent="submit"><component :is="component" v-model="selection" :options="options" /></form>`,
      },
      {
        attachTo: document.body,
        global: {
          plugins: [
            createStore({ getters: { 'accounts/isRTL': () => false } }),
          ],
        },
      }
    );
    try {
      await wrapper.get('button').trigger('click');
      await flushPromises();
      const option = wrapper
        .findAllComponents(DropdownItem)
        .find(item => item.text().includes('One'));
      expect(option.find('button').exists()).toBe(true);
      const action = option.get('button');
      expect(action.element.type).toBe('button');
      action.element.focus();
      action.element.click();
      await flushPromises();
      expect(selection.value).toEqual(expected);
      expect(submit).not.toHaveBeenCalled();
      if (name !== 'multiple') {
        wrapper.get('button').element.focus();
        await wrapper.get('button').trigger('click');
        await flushPromises();
      }
      document.activeElement.dispatchEvent(
        new KeyboardEvent('keydown', {
          key: 'Escape',
          bubbles: true,
          cancelable: true,
        })
      );
      await flushPromises();
      expect(wrapper.findComponent(DropdownBody).exists()).toBe(false);
      expect(document.activeElement).toBe(wrapper.get('button').element);
      expect(selection.value).toEqual(expected);
    } finally {
      wrapper.unmount();
    }
  }
);

it.each([
  ['filters', FilterSelect, 0, [{ value: 1, label: 'One' }]],
  ['automations', MultiSelect, [], [{ id: 1, name: 'One' }]],
  ['Captain', SingleSelect, {}, [{ id: 1, name: 'One' }]],
])(
  'consumes Escape before the dialog in %s',
  async (name, component, initial, options) => {
    const selection = ref(initial);
    const wrapper = mount(
      {
        components: { Dialog },
        setup: () => ({
          component: markRaw(component),
          selection,
          options: Array.from({ length: 10 }, (_, index) => ({
            ...options[0],
            id: index + 1,
            value: index + 1,
          })),
        }),
        template:
          '<Dialog ref="dialog" title="Edit"><component :is="component" v-model="selection" :options="options" /></Dialog>',
      },
      {
        attachTo: document.body,
        global: {
          plugins: [
            createStore({ getters: { 'accounts/isRTL': () => false } }),
          ],
        },
      }
    );
    try {
      const dialog = wrapper.getComponent(Dialog);
      const native = document.body.querySelector('dialog');
      native.showModal = vi.fn(() => native.setAttribute('open', ''));
      native.close = vi.fn(() => native.removeAttribute('open'));
      await dialog.vm.open();
      await flushPromises();
      const select = wrapper.getComponent(component);
      await select.get('button').trigger('click');
      await flushPromises();
      const search = select.getComponent(SearchInput).get('input');
      await search.setValue('One');
      search.element.focus();
      const first = new KeyboardEvent('keydown', {
        key: 'Escape',
        bubbles: true,
        cancelable: true,
      });
      search.element.dispatchEvent(first);
      await flushPromises();
      expect(first.defaultPrevented).toBe(true);
      expect(select.findComponent(DropdownBody).exists()).toBe(false);
      expect(native.open).toBe(true);
      expect(native.close).not.toHaveBeenCalled();
      const second = new KeyboardEvent('keydown', {
        key: 'Escape',
        bubbles: true,
        cancelable: true,
      });
      document.activeElement.dispatchEvent(second);
      expect(second.defaultPrevented).toBe(false);
      native.dispatchEvent(new Event('cancel', { cancelable: true }));
      await flushPromises();
      expect(native.open).toBe(false);
      expect(native.close).toHaveBeenCalledOnce();
    } finally {
      wrapper.unmount();
    }
  }
);
