import { shallowMount } from '@vue/test-utils';
import AgendaSidebar from '../AgendaSidebar.vue';
import AppointmentOriginLogo from 'dashboard/components/widgets/conversation/AppointmentOriginLogo.vue';
import AppointmentParticipants from '../AppointmentParticipants.vue';

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: { value: {} } }),
}));

it.each(['confirmed', 'pending'])(
  'Q1 keeps the client and appointment details compact, with written status only for %s when needed',
  appointmentStatus => {
    const wrapper = shallowMount(AgendaSidebar, {
      props: {
        groups: [
          {
            key: '2030-01-15',
            label: 'Tuesday',
            events: [
              {
                id: 'compact',
                summary: 'Consultation',
                calendar_service_name: 'Consultation',
                contact: { name: 'Sofía Ruiz' },
                personName: 'Ana Vélez',
                calendar_place_name: 'Room 1',
                appointment_status: appointmentStatus,
                start: '2030-01-15T10:00:00-05:00',
                end: '2030-01-15T11:00:00-05:00',
              },
            ],
          },
        ],
      },
      global: {
        stubs: { AppointmentParticipants: false },
        mocks: { $t: key => key },
      },
    });
    const participants = wrapper.getComponent(AppointmentParticipants);
    expect(participants.props('compact')).toBe(true);
    expect(participants.text()).toContain('Sofía Ruiz');
    expect(participants.text()).toContain('Consultation · Ana Vélez · Room 1');
    expect(
      participants.text().includes('SIDEBAR.CALENDAR_PAGE.STATUS.PENDING')
    ).toBe(appointmentStatus === 'pending');
    expect(participants.text()).not.toContain(
      'SIDEBAR.CALENDAR_PAGE.STATUS.CONFIRMED'
    );
    wrapper.unmount();
  }
);

it.each(['confirmed', 'cancelled'])(
  'keeps one origin icon and accessible Captain details for %s events',
  appointmentStatus => {
    const event = {
      id: 'a',
      summary: 'Consultation',
      start: '2030-01-15T10:00:00-05:00',
      end: '2030-01-15T11:00:00-05:00',
      appointment_status: appointmentStatus,
      origin: { type: 'google', by_captain: true },
    };
    const wrapper = shallowMount(AgendaSidebar, {
      props: {
        groups: [{ key: '2030-01-15', label: 'Tuesday', events: [event] }],
      },
      global: { mocks: { $t: key => key } },
    });
    if (appointmentStatus === 'cancelled') {
      expect(
        wrapper.getComponent(AppointmentOriginLogo).props('singleIcon')
      ).toBe(true);
    } else {
      expect(wrapper.findComponent(AppointmentOriginLogo).exists()).toBe(false);
    }
    const label = wrapper.get('button').attributes('aria-label');
    expect(label).toContain('Consultation');
    expect(label).toContain('CONVERSATION_SIDEBAR.CALENDAR.ORIGIN.GOOGLE');
    expect(label).toContain('CONVERSATION_SIDEBAR.CALENDAR.ORIGIN.CAPTAIN');
    expect(wrapper.classes()).toContain('xl:flex');
    wrapper.unmount();
  }
);
