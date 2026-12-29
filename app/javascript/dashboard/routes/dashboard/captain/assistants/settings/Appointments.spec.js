import { mount } from '@vue/test-utils';
import Appointments from './Appointments.vue';
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { assistantId: '3' } }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountScopedRoute: name => ({ name }) }),
}));
it('links the assistant to the single appointment settings owner', () => {
  const wrapper = mount(Appointments, {
    global: {
      stubs: {
        SettingsPageLayout: { template: '<div><slot /></div>' },
        RouterLink: {
          name: 'RouterLink',
          props: ['to'],
          template: '<a><slot /></a>',
        },
      },
    },
  });
  expect(wrapper.findComponent({ name: 'RouterLink' }).props('to')).toEqual({
    name: 'settings_calendars',
    query: { tab: 'agente', assistant: '3' },
  });
  expect(
    wrapper.findComponent({ name: 'AssistantAppointmentsForm' }).exists()
  ).toBe(false);
});
