import { shallowMount, flushPromises } from '@vue/test-utils';
import WeeklyAvailability from '../WeeklyAvailability.vue';
import InboxProactiveAlerts from '../InboxProactiveAlerts.vue';

describe('Inbox working hours with team alerts', () => {
  const dispatch = vi.fn();
  const first = {
    id: 1,
    channel_type: 'Channel::Whatsapp',
    timezone: 'America/Guayaquil',
    working_hours_enabled: true,
    working_hours: [],
    proactive_alerts: {
      enabled: true,
      unanswered_minutes: 30,
      whatsapp_window_minutes: 60,
      escalate: false,
    },
  };
  const second = {
    id: 2,
    channel_type: 'Channel::Email',
    timezone: 'America/New_York',
    working_hours_enabled: false,
    working_hours: [],
  };
  const mountPage = () =>
    shallowMount(WeeklyAvailability, {
      props: { inbox: first },
      global: {
        mocks: {
          $t: key => key,
          $store: {
            getters: { 'inboxes/getUIFlags': { isUpdating: false } },
            dispatch,
          },
        },
      },
    });
  beforeEach(() => dispatch.mockReset().mockResolvedValue());

  it('saves alert choices together with this inbox schedule and timezone', async () => {
    const wrapper = mountPage();
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith(
      'inboxes/updateInbox',
      expect.objectContaining({
        id: 1,
        timezone: 'America/Guayaquil',
        working_hours_enabled: true,
        proactive_alerts: first.proactive_alerts,
      })
    );
  });

  it('resets unsaved alert choices when navigating to an inbox with another timezone and schedule', async () => {
    const wrapper = mountPage();
    await wrapper
      .findComponent(InboxProactiveAlerts)
      .vm.$emit('update:modelValue', {
        enabled: true,
        unanswered_minutes: 240,
        whatsapp_window_minutes: 240,
        escalate: false,
      });
    await wrapper.setProps({ inbox: second });
    const controls = wrapper.findComponent(InboxProactiveAlerts);
    expect(controls.props('modelValue')).toEqual({
      enabled: false,
      unanswered_minutes: 120,
      escalate: true,
    });
    expect(controls.props('workingHoursEnabled')).toBe(false);
    expect(controls.props('timezone')).toBe('America/New_York');
    await wrapper.get('form').trigger('submit');
    expect(dispatch).toHaveBeenCalledWith(
      'inboxes/updateInbox',
      expect.objectContaining({ id: 2, proactive_alerts: { enabled: false } })
    );
  });

  it('retains the edited choices if saving fails', async () => {
    dispatch.mockRejectedValueOnce(new Error('422'));
    const wrapper = mountPage();
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(
      wrapper.findComponent(InboxProactiveAlerts).props('modelValue')
    ).toEqual(first.proactive_alerts);
  });
});
