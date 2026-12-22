import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import AddAgent from '../AddAgent.vue';

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn() }),
  useMapGetter: key => ref(key === 'customRole/getCustomRoles' ? [] : {}),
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
