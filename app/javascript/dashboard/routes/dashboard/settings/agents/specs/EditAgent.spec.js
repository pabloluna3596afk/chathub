import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import EditAgent from '../EditAgent.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';

const { dispatch } = vi.hoisted(() => ({ dispatch: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: key =>
    ref(
      key === 'customRole/getCustomRoles' ? [{ id: 5, name: 'Supervisor' }] : {}
    ),
}));

const render = (props = {}) =>
  mount(EditAgent, {
    props: {
      id: 3,
      name: 'Ana',
      email: 'ana@example.test',
      type: 'agent',
      availability: 'online',
      ...props,
    },
  });

beforeEach(() => dispatch.mockReset());

it.each([
  ['administrator', { role: 'administrator', custom_role_id: null }],
  [5, { custom_role_id: 5 }],
])('saves role %s and availability', async (role, payload) => {
  const wrapper = render();
  expect(wrapper.find('select').exists()).toBe(false);
  const [roles, availability] = wrapper.findAllComponents(ComboBox);
  roles.vm.$emit('update:modelValue', role);
  availability.vm.$emit('update:modelValue', 'busy');
  await wrapper.get('form').trigger('submit');
  await flushPromises();
  expect(dispatch).toHaveBeenCalledWith('agents/update', {
    id: 3,
    availability: 'busy',
    ...payload,
  });
  wrapper.unmount();
});

it('starts from the saved custom role and always lets the saved status be chosen again', () => {
  const wrapper = render({ customRoleId: 5 });
  const [roles, availability] = wrapper.findAllComponents(ComboBox);
  expect(roles.props('modelValue')).toBe(5);
  expect(roles.props('allowDeselect')).toBe(false);
  expect(availability.props('modelValue')).toBe('online');
  expect(availability.props('allowDeselect')).toBe(false);
  expect(availability.props('options').some(({ disabled }) => disabled)).toBe(
    false
  );
  wrapper.unmount();
});
