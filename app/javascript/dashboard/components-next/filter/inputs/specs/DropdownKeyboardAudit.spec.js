import { mount, flushPromises } from '@vue/test-utils';
import { markRaw, ref } from 'vue';
import { createStore } from 'vuex';
import SingleSelect from '../SingleSelect.vue';
import MultiSelect from '../MultiSelect.vue';
import FilterSelect from '../FilterSelect.vue';
import DropdownBody from '../../../dropdown-menu/base/DropdownBody.vue';
import DropdownItem from '../../../dropdown-menu/base/DropdownItem.vue';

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
