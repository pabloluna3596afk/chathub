import { mount, flushPromises } from '@vue/test-utils';
import CalendarConnectionSettings from '../CalendarConnectionSettings.vue';
import { computed, defineComponent, onMounted, ref } from 'vue';
import { useCitasPanel } from '../useCitasPanel';
import CalendarAPI from 'dashboard/api/integrations/calendar';

vi.mock('dashboard/api/integrations/calendar', () => ({
  default: { getConnections: vi.fn(), getCalendars: vi.fn() },
}));

it.each(['google_authorization_required', 'temporary'])(
  'R4-03 preserves recovery controls when one calendar list fails: %s',
  async code => {
    CalendarAPI.getConnections.mockResolvedValue({
      data: {
        configured: true,
        payload: [{ id: 2, provider: 'google', email: 'calendar@local.test' }],
      },
    });
    CalendarAPI.getCalendars.mockRejectedValue({
      response: { status: 422, data: { code } },
    });
    const Harness = defineComponent({
      components: { CalendarConnectionSettings },
      setup() {
        const panel = useCitasPanel({
          store: {
            dispatch: async () => (await CalendarAPI.getConnections()).data,
          },
          accountId: ref(1),
          captainEnabled: () => false,
        });
        onMounted(panel.loadConnections);
        const state = computed(() => ({
          connections: panel.connections.value,
          calendars: panel.calendars.value,
          errors: panel.calendarErrors,
          configured: panel.googleConfigured.value,
          loading: panel.loading.connections,
        }));
        return { state };
      },
      template: '<CalendarConnectionSettings :state="state" />',
    });
    const wrapper = mount(Harness, {
      global: {
        stubs: {
          Button: {
            name: 'Button',
            props: ['label', 'intent'],
            template: '<button>{{label}}</button>',
          },
          Dialog: true,
          Switch: true,
        },
      },
    });
    await flushPromises();
    const labels = wrapper
      .findAllComponents({ name: 'Button' })
      .map(button => button.props('label'));
    expect(labels).toContain('APPOINTMENTS_SETUP.RECONNECT');
    expect(labels).toContain('APPOINTMENTS_SETUP.DISCONNECT');
    expect(labels).toContain('APPOINTMENTS_SETUP.RETRY');
    expect(labels).not.toContain('APPOINTMENTS_SETUP.CONNECT');
    expect(
      wrapper
        .findAllComponents({ name: 'Button' })
        .filter(button => button.props('intent') === 'primary')
    ).toHaveLength(1);
    expect(
      wrapper.findComponent(CalendarConnectionSettings).props('state').errors[2]
    ).toBe(code === 'temporary' ? 'temporary' : 'authorization');
    expect(wrapper.text()).toContain(
      code === 'temporary'
        ? 'APPOINTMENTS_SETUP.CONNECTION_TEMPORARY'
        : 'APPOINTMENTS_SETUP.CONNECTION_PERMISSION'
    );
    wrapper.unmount();
  }
);
