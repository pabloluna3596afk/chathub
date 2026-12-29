import { mount, shallowMount } from '@vue/test-utils';
import AgentSelector from '../AgentSelector.vue';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';

it('keeps same-name agents distinct by their IDs', () => {
  const wrapper = shallowMount(AgentSelector, {
    props: {
      modelValue: [1],
      agents: [
        { id: 1, name: 'Sam' },
        { id: 2, name: 'Sam' },
      ],
    },
  });
  const input = wrapper.getComponent(TagInput);
  expect(input.props('menuItems').map(item => item.value)).toEqual([2]);
  input.vm.$emit('add', { value: 2 });
  expect(wrapper.emitted('update:modelValue').at(-1)).toEqual([[1, 2]]);
  wrapper.unmount();
});

it('closes the shared agent menu with Escape from its input', async () => {
  const wrapper = mount(TagInput, {
    props: {
      modelValue: [],
      showDropdown: true,
      autoOpenDropdown: true,
      menuItems: [{ value: 1, action: 'select', label: 'Sam' }],
    },
  });
  expect(wrapper.findComponent({ name: 'DropdownMenu' }).exists()).toBe(true);
  wrapper.getComponent({ name: 'InlineInput' }).vm.$emit('escapePress');
  await wrapper.vm.$nextTick();
  expect(wrapper.findComponent({ name: 'DropdownMenu' }).exists()).toBe(false);
  wrapper.unmount();
});
