import { shallowMount, flushPromises } from '@vue/test-utils';
import CalendarScheduleEditor from '../CalendarScheduleEditor.vue';
import { CalendarSchedulesAPI } from 'dashboard/api/integrations/calendarBooking';

vi.mock('dashboard/api/integrations/calendarBooking', () => ({
  CalendarSchedulesAPI: { update: vi.fn().mockResolvedValue({}) },
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: { value: {} } }),
}));
const general = {
  weekly_intervals: {
    1: [
      [480, 780],
      [840, 1080],
    ],
  },
  closed_dates: [],
  working_days: [],
  hour_start: 8,
  hour_end: 18,
};

it('keeps five inherited weeks collapsed and copies the actual general break when customizing', async () => {
  const wrapper = shallowMount(CalendarScheduleEditor, {
    props: {
      general,
      calendars: Array.from({ length: 5 }, (_, id) => ({
        ...general,
        id: id + 1,
        summary: `Person ${id}`,
        is_enabled: true,
        inherits_general: true,
      })),
    },
  });
  expect(wrapper.findAllComponents({ name: 'TimeField' })).toHaveLength(4);
  wrapper
    .findAllComponents({ name: 'Button' })
    .find(button => button.props('label') === 'APPOINTMENTS_SETUP.CHANGE')
    .vm.$emit('click');
  await flushPromises();
  expect(wrapper.findAllComponents({ name: 'TimeField' })).toHaveLength(8);
  await wrapper.vm.save();
  expect(CalendarSchedulesAPI.update).toHaveBeenCalledWith(
    1,
    expect.objectContaining({
      inherit_general: false,
      weekly_intervals: expect.objectContaining({
        1: [
          [480, 780],
          [840, 1080],
        ],
      }),
    })
  );
  expect(CalendarSchedulesAPI.update).toHaveBeenCalledWith(2, {
    inherit_general: true,
  });
  wrapper.vm.discard();
  await flushPromises();
  expect(wrapper.findAllComponents({ name: 'TimeField' })).toHaveLength(4);
  wrapper.unmount();
});
