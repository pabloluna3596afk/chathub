import { mount } from '@vue/test-utils';
import PreChatFields from '../PreChatFields.vue';

const field = {
  name: 'emailAddress',
  type: 'email',
  enabled: true,
  required: false,
};

it('reports checkbox changes and leaves saving to the form', async () => {
  const wrapper = mount(PreChatFields, {
    props: { preChatFields: [field] },
    global: {
      stubs: {
        Draggable: {
          props: ['modelValue'],
          template:
            '<tbody><slot v-for="element in modelValue" name="item" :element="element" /></tbody>',
        },
      },
    },
  });
  expect(wrapper.find('[role=switch]').exists()).toBe(false);
  const [enabled, required] = wrapper.findAll('input[type=checkbox]');
  await required.setValue(true);
  await enabled.setValue(false);
  expect(wrapper.emitted('update').map(([, type]) => type)).toEqual([
    'required',
    'enabled',
  ]);
});
