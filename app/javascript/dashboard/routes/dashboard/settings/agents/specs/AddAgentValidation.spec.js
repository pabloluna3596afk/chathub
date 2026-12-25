import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import AddAgent from '../AddAgent.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';

const { dispatch } = vi.hoisted(() => ({ dispatch: vi.fn() }));

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: key =>
    ref(
      key === 'customRole/getCustomRoles' ? [{ id: 5, name: 'Supervisor' }] : {}
    ),
}));

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: ref(1), currentAccount: ref({}) }),
}));

it('associates an invalid agent email with its explanation', async () => {
  const wrapper = mount(AddAgent);
  const input = wrapper.get('input[type="email"]');
  await input.setValue('invalid');
  await input.trigger('blur');
  await flushPromises();
  expect(input.attributes('aria-invalid')).toBe('true');
  expect(input.attributes('aria-describedby')).toBe('new-agent-email-error');
  expect(wrapper.get('#new-agent-email-error').text()).toBe(
    'AGENT_MGMT.ADD.FORM.EMAIL.ERROR'
  );
  expect(wrapper.get('button[type="submit"]').attributes()).toHaveProperty(
    'disabled'
  );
  wrapper.unmount();
});

it.each([
  ['agent', { role: 'agent' }],
  ['administrator', { role: 'administrator' }],
  [5, { custom_role_id: 5 }],
])('invites with role %s from the shared list', async (role, payload) => {
  const wrapper = mount(AddAgent);
  expect(wrapper.find('select').exists()).toBe(false);
  const list = wrapper.getComponent(ComboBox);
  expect(list.props('modelValue')).toBe('agent');
  expect(list.props('allowDeselect')).toBe(false);
  await wrapper.get('input[type="text"]').setValue('Ana');
  await wrapper.get('input[type="email"]').setValue('ana@example.test');
  list.vm.$emit('update:modelValue', role);
  await wrapper.get('form').trigger('submit');
  await flushPromises();
  expect(dispatch).toHaveBeenCalledWith('agents/create', {
    name: 'Ana',
    email: 'ana@example.test',
    ...payload,
  });
  wrapper.unmount();
});
