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

it('R5-01 preserves changed hours when a person adds a calendar, and discards to the latest server values', async () => {
  CalendarSchedulesAPI.update.mockClear();
  const wrapper = shallowMount(CalendarScheduleEditor, {
    global: { stubs: { BusinessDay: false } },
    props: { general, calendars: [] },
  });
  wrapper
    .findAllComponents({ name: 'TimeField' })[1]
    .vm.$emit('update:modelValue', '12:15');
  await flushPromises();
  await wrapper.setProps({
    general: structuredClone(general),
    calendars: [
      {
        ...general,
        id: 9,
        summary: 'New person',
        is_enabled: true,
        inherits_general: true,
      },
    ],
  });
  expect(
    wrapper.findAllComponents({ name: 'TimeField' })[1].props('modelValue')
  ).toBe('12:15');
  expect(wrapper.emitted('dirty').at(-1)).toEqual([true]);
  expect(CalendarSchedulesAPI.update).not.toHaveBeenCalled();
  expect(wrapper.text()).toContain('New person');
  wrapper.vm.discard();
  await flushPromises();
  expect(
    wrapper.findAllComponents({ name: 'TimeField' })[1].props('modelValue')
  ).toBe('13:00');
  expect(wrapper.emitted('dirty').at(-1)).toEqual([false]);
  wrapper.unmount();
});

it('keeps five inherited weeks collapsed and copies the actual general break when customizing', async () => {
  const wrapper = shallowMount(CalendarScheduleEditor, {
    global: { stubs: { BusinessDay: false } },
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
  expect(CalendarSchedulesAPI.update).not.toHaveBeenCalledWith(
    2,
    expect.anything()
  );
  wrapper.vm.discard();
  await flushPromises();
  expect(wrapper.findAllComponents({ name: 'TimeField' })).toHaveLength(4);
  wrapper.unmount();
});

it('P9 copies breaks only to open days and keeps closed dates in the saved draft', async () => {
  CalendarSchedulesAPI.update.mockClear();
  const wrapper = shallowMount(CalendarScheduleEditor, {
    global: { stubs: { BusinessDay: false } },
    props: {
      general: {
        ...general,
        closed_dates: ['2030-01-16'],
        weekly_intervals: {
          1: [
            [480, 720],
            [780, 1020],
          ],
          2: [[540, 1080]],
          3: [],
          4: [[600, 960]],
        },
      },
      calendars: [],
    },
  });
  const copy = wrapper
    .findAllComponents({ name: 'Button' })
    .find(button => button.props('label') === 'APPOINTMENTS_SETUP.COPY_DAYS');
  copy.vm.$emit('click');
  await flushPromises();
  expect(wrapper.emitted('dirty').at(-1)).toEqual([true]);
  expect(CalendarSchedulesAPI.update).not.toHaveBeenCalled();
  await wrapper.vm.save();
  expect(CalendarSchedulesAPI.update).toHaveBeenCalledWith('general', {
    weekly_intervals: {
      0: [],
      1: [
        [480, 720],
        [780, 1020],
      ],
      2: [
        [480, 720],
        [780, 1020],
      ],
      3: [],
      4: [
        [480, 720],
        [780, 1020],
      ],
      5: [],
      6: [],
    },
    closed_dates: ['2030-01-16'],
  });
  wrapper.vm.discard();
  await flushPromises();
  expect(wrapper.emitted('dirty').at(-1)).toEqual([false]);
  wrapper.unmount();
});

it('keeps the selected calendar hours open after discarding another tab', async () => {
  const wrapper = shallowMount(CalendarScheduleEditor, {
    global: { stubs: { BusinessDay: false } },
    props: {
      general,
      selectedCalendarId: 9,
      calendars: [
        {
          ...general,
          id: 9,
          summary: 'Selected',
          is_enabled: true,
          inherits_general: false,
        },
      ],
    },
  });
  wrapper.vm.discard();
  await flushPromises();
  const selected = wrapper
    .findAll('section')
    .find(section => section.text().includes('Selected'));
  expect(selected.findAllComponents({ name: 'TimeField' })).toHaveLength(4);
  wrapper.unmount();
});
