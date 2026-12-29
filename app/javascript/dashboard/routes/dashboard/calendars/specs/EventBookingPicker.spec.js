import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import EventBookingPicker from '../EventBookingPicker.vue';
import CalendarAPI from 'dashboard/api/integrations/calendar';
import CalendarBooking, {
  CalendarResourcesAPI,
  CalendarServicesAPI,
} from 'dashboard/api/integrations/calendarBooking';

const accountTimezone = vi.hoisted(() => ({ value: 'America/Guayaquil' }));

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: ref({ calendar_timezone: accountTimezone.value }),
  }),
}));
vi.mock('dashboard/api/integrations/calendar', () => ({
  default: { getEventAvailability: vi.fn() },
}));
vi.mock('dashboard/api/integrations/calendarBooking', () => ({
  default: { availability: vi.fn() },
  CalendarResourcesAPI: { get: vi.fn() },
  CalendarServicesAPI: { get: vi.fn() },
}));
const service = {
  id: 2,
  name: 'Consulta',
  active: true,
  duration_minutes: 30,
  calendar_resource_ids: [4],
};
const person = { id: 4, name: 'Ana', active: true, kind: 'external' };
const slot = {
  start: '2030-01-15T10:00:00-05:00',
  end: '2030-01-15T10:30:00-05:00',
  calendar_resource_id: 4,
  summary: 'Consulta con Ana',
  connection_id: 1,
  calendar_id: 'ana',
};
const wrappers = [];
const render = async props => {
  const wrapper = shallowMount(EventBookingPicker, {
    props: { date: '2030-01-15', ...props },
  });
  wrappers.push(wrapper);
  await flushPromises();
  return wrapper;
};
beforeEach(() => {
  accountTimezone.value = 'America/Guayaquil';
  CalendarServicesAPI.get.mockResolvedValue({ data: { payload: [service] } });
  CalendarResourcesAPI.get.mockResolvedValue({ data: { payload: [person] } });
  CalendarBooking.availability.mockResolvedValue({ data: { payload: [slot] } });
});

it.each([10, 20, 30, 60])(
  'shows aligned times for a %i minute service without changing the availability request',
  async duration => {
    CalendarServicesAPI.get.mockResolvedValue({
      data: { payload: [{ ...service, duration_minutes: duration }] },
    });
    const candidates = [0, 5, 15, 20, 30, 40, 45].map(minute => ({
      ...slot,
      start: `2030-01-15T10:${String(minute).padStart(2, '0')}:00-05:00`,
    }));
    CalendarBooking.availability.mockResolvedValue({
      data: { payload: candidates },
    });
    const wrapper = await render();
    const step = Math.max(15, Math.min(30, duration));
    expect(wrapper.vm.$.setupState.uniqueSlots.map(item => item.start)).toEqual(
      candidates
        .filter(
          item =>
            (Number(item.start.slice(11, 13)) * 60 +
              Number(item.start.slice(14, 16))) %
              step ===
            0
        )
        .map(item => item.start)
    );
    expect(CalendarBooking.availability.mock.calls[0][0]).not.toHaveProperty(
      'step_minutes'
    );
    expect(wrapper.text()).not.toContain('APPOINTMENTS_SETUP.MORNING');
  }
);
afterEach(() => wrappers.splice(0).forEach(wrapper => wrapper.unmount()));

it('labels upcoming times by business today, tomorrow and date instead of grouping by time of day', async () => {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date('2030-01-16T02:00:00Z'));
  try {
    CalendarBooking.availability.mockResolvedValue({
      data: {
        payload: [
          { ...slot, start: '2030-01-16T02:00:00Z' },
          { ...slot, start: '2030-01-16T13:00:00Z' },
          { ...slot, start: '2030-01-17T13:00:00Z' },
        ],
      },
    });
    const wrapper = await render({ date: '2030-01-17' });
    const labels = wrapper
      .findAllComponents({ name: 'Button' })
      .map(button => button.props('label'));
    expect(labels).toContain('APPOINTMENTS_SETUP.TODAY 21:00');
    expect(labels).toContain('APPOINTMENTS_SETUP.TOMORROW 08:00');
    expect(labels).toContain('Thu, Jan 17 08:00');
    expect(wrapper.text()).not.toContain('APPOINTMENTS_SETUP.MORNING');
    expect(wrapper.text()).not.toContain('APPOINTMENTS_SETUP.AFTERNOON');
  } finally {
    vi.useRealTimers();
  }
});

it('uses the account zone when the browser is on a different day', async () => {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date('2030-01-16T02:00:00Z'));
  accountTimezone.value = 'Asia/Tokyo';
  try {
    CalendarBooking.availability.mockResolvedValue({
      data: { payload: [{ ...slot, start: '2030-01-16T02:00:00Z' }] },
    });
    const wrapper = await render();
    expect(
      wrapper
        .findAllComponents({ name: 'Button' })
        .map(button => button.props('label'))
    ).toContain('APPOINTMENTS_SETUP.TODAY 11:00');
  } finally {
    vi.useRealTimers();
  }
});

it.each([
  ['2030-01-16T04:59:00Z', 'APPOINTMENTS_SETUP.TOMORROW 08:00'],
  ['2030-01-16T05:01:00Z', 'APPOINTMENTS_SETUP.TODAY 08:00'],
])(
  'labels the same appointment correctly when opened across business midnight at %s',
  async (now, expected) => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date(now));
    try {
      CalendarBooking.availability.mockResolvedValue({
        data: { payload: [{ ...slot, start: '2030-01-16T13:00:00Z' }] },
      });
      const wrapper = await render();
      expect(
        wrapper
          .findAllComponents({ name: 'Button' })
          .map(button => button.props('label'))
      ).toContain(expected);
    } finally {
      vi.useRealTimers();
    }
  }
);

it('groups expanded times into morning, afternoon and evening in the account zone', async () => {
  CalendarBooking.availability.mockResolvedValue({
    data: {
      payload: [10, 14, 19].map(hour => ({
        ...slot,
        start: `2030-01-15T${hour}:00:00-05:00`,
      })),
    },
  });
  const wrapper = await render();
  wrapper
    .findAllComponents({ name: 'Button' })
    .find(button => button.props('label') === 'CITAS_SIMPLE.OTHER_TIME')
    .vm.$emit('click');
  await flushPromises();
  expect(wrapper.text()).toContain('APPOINTMENTS_SETUP.MORNING');
  expect(wrapper.text()).toContain('APPOINTMENTS_SETUP.AFTERNOON');
  expect(wrapper.text()).toContain('APPOINTMENTS_SETUP.EVENING');
  expect(
    wrapper.vm.$.setupState.timeGroups.map(group => group.slots.length)
  ).toEqual([1, 1, 1]);
});

it.each([[[]], [[99]]])(
  'explains missing active service assignments (%j) without requesting availability',
  async ids => {
    CalendarServicesAPI.get.mockResolvedValue({
      data: { payload: [{ ...service, calendar_resource_ids: ids }] },
    });
    const wrapper = await render();
    expect(wrapper.get('[role="status"]').text()).toContain(
      'APPOINTMENTS_SETUP.MISSING_SERVICE_PEOPLE'
    );
    expect(wrapper.text()).not.toContain('APPOINTMENTS_SETUP.TIMES_ERROR');
    expect(wrapper.text()).not.toContain('APPOINTMENTS_SETUP.NO_TIMES');
    expect(CalendarBooking.availability).not.toHaveBeenCalled();
    expect(wrapper.emitted('selection').at(-1)).toEqual([null]);
  }
);

it('omits unique choices and emits the server resource and title after one time tap', async () => {
  const wrapper = await render();
  expect(wrapper.findComponent({ name: 'PersonSelect' }).exists()).toBe(false);
  expect(wrapper.findComponent({ name: 'ComboBox' }).exists()).toBe(false);
  const time = wrapper
    .findAllComponents({ name: 'Button' })
    .find(button => button.props('label').endsWith(' 10:00'));
  await time.vm.$emit('click');
  expect(wrapper.emitted('selection').at(-1)[0]).toMatchObject({
    ...slot,
    calendar_service_id: 2,
  });
});

it('uses the old manual mode only when the loaded catalog is empty', async () => {
  CalendarServicesAPI.get.mockResolvedValue({ data: { payload: [] } });
  const wrapper = await render();
  expect(wrapper.emitted('mode').at(-1)).toEqual([false]);
  expect(wrapper.emitted('blocked').at(-1)).toEqual([false]);
  expect(CalendarBooking.availability).not.toHaveBeenCalled();
});

it('keeps saving blocked after a catalog failure', async () => {
  CalendarServicesAPI.get.mockRejectedValue(new Error('network'));
  const wrapper = await render();
  expect(wrapper.find('[role="alert"]').exists()).toBe(true);
  expect(wrapper.emitted('blocked').at(-1)).toEqual([true]);
  expect(wrapper.emitted('mode')).toBeUndefined();
});

it('keeps the old time visible and uses the existing appointment availability contract when moving', async () => {
  CalendarAPI.getEventAvailability.mockResolvedValue({
    data: { payload: [slot] },
  });
  const event = {
    id: 'event-1',
    connection_id: 1,
    calendar_id: 'ana',
    start: '2030-01-15T09:00:00-05:00',
  };
  const wrapper = await render({ event });
  expect(
    wrapper.find('[data-testid="previous-appointment-time"]').exists()
  ).toBe(true);
  expect(CalendarAPI.getEventAvailability).toHaveBeenCalledWith(
    expect.objectContaining({
      event_id: 'event-1',
      calendar_id: 'ana',
      connection_id: 1,
    }),
    expect.objectContaining({ signal: expect.any(AbortSignal) })
  );
  expect(CalendarBooking.availability).not.toHaveBeenCalled();
  expect(
    CalendarAPI.getEventAvailability.mock.calls.every(
      ([query]) =>
        new Date(query.to) - new Date(query.from) <= 7 * 24 * 60 * 60 * 1000
    )
  ).toBe(true);
});

it('discards an obsolete response after changing the day', async () => {
  let finishOld;
  CalendarBooking.availability.mockReturnValueOnce(
    new Promise(resolve => {
      finishOld = resolve;
    })
  );
  const wrapper = shallowMount(EventBookingPicker, {
    props: { date: '2030-01-15' },
  });
  wrappers.push(wrapper);
  await flushPromises();
  const signal = CalendarBooking.availability.mock.calls[0][1].signal;
  await wrapper.setProps({ date: '2030-01-16' });
  await flushPromises();
  finishOld({ data: { payload: [] } });
  await flushPromises();
  expect(signal.aborted).toBe(true);
  expect(wrapper.vm.$.setupState.slots).toEqual([slot]);
});

it('prefetches the first service and reports subsequent selections', async () => {
  CalendarServicesAPI.get.mockResolvedValue({
    data: { payload: [service, { ...service, id: 3, name: 'Control' }] },
  });
  const wrapper = await render();
  expect(wrapper.text()).toContain('CITAS_SIMPLE.NEXT_TIMES');
  expect(CalendarBooking.availability).toHaveBeenCalled();
  const choice = wrapper
    .findAllComponents({ name: 'Button' })
    .find(button => button.props('label').startsWith('Control'));
  choice.vm.$emit('click');
  await flushPromises();
  expect(wrapper.emitted('service').at(-1)).toEqual([3]);
  expect(choice.props('color')).toBe('blue');
  expect(choice.props('variant')).toBe('faded');
  expect(wrapper.text()).toContain('CITAS_SIMPLE.NEXT_TIMES');
});

it('shows upcoming slots first and offers a next-day shortcut in the expanded day picker', async () => {
  CalendarBooking.availability.mockImplementation(async ({ from, to }) => ({
    data: {
      payload:
        new Date(to) - new Date(from) > 86400000
          ? [{ ...slot, start: '2030-01-18T10:00:00-05:00' }]
          : [],
    },
  }));
  const wrapper = await render();
  expect(wrapper.vm.$.setupState.slots).toHaveLength(1);
  const expand = wrapper
    .findAllComponents({ name: 'Button' })
    .find(button => button.props('label') === 'CITAS_SIMPLE.OTHER_TIME');
  expand.vm.$emit('click');
  await flushPromises();
  expect(wrapper.text()).toContain('APPOINTMENTS_SETUP.NO_TIMES');
  const next = wrapper
    .findAllComponents({ name: 'Button' })
    .find(
      button =>
        button.props('label') === 'APPOINTMENTS_SETUP.NEXT_AVAILABLE_DAY'
    );
  expect(next).toBeDefined();
  next.vm.$emit('click');
  expect(wrapper.emitted('update:date').at(-1)).toEqual(['2030-01-18']);
});

it('does not promise a next day when availability is incomplete', async () => {
  CalendarBooking.availability.mockResolvedValue({
    data: { payload: [], unavailable_calendar_ids: ['ana'] },
  });
  const wrapper = await render();
  expect(wrapper.text()).toContain('APPOINTMENTS_SETUP.TIMES_ERROR');
  expect(wrapper.text()).not.toContain('APPOINTMENTS_SETUP.NO_TIMES');
  expect(wrapper.text()).not.toContain('APPOINTMENTS_SETUP.NEXT_AVAILABLE_DAY');
});

it('requests each range once and reuses it when returning to a service', async () => {
  CalendarBooking.availability.mockClear();
  CalendarServicesAPI.get.mockResolvedValue({
    data: { payload: [service, { ...service, id: 3 }] },
  });
  const wrapper = await render();
  const state = wrapper.vm.$.setupState;
  const firstCalls = CalendarBooking.availability.mock.calls.length;
  expect(firstCalls).toBe(3);
  expect(
    new Set(
      CalendarBooking.availability.mock.calls.map(([params]) =>
        JSON.stringify(params)
      )
    ).size
  ).toBe(firstCalls);
  state.serviceId = 3;
  await flushPromises();
  const afterChange = CalendarBooking.availability.mock.calls.length;
  state.serviceId = 2;
  await flushPromises();
  expect(CalendarBooking.availability).toHaveBeenCalledTimes(afterChange);
  expect(state.slots).toEqual([slot]);
});

it('shows a ready person while another person is still loading', async () => {
  let finishSlow;
  CalendarResourcesAPI.get.mockResolvedValue({
    data: { payload: [person, { ...person, id: 5 }] },
  });
  CalendarServicesAPI.get.mockResolvedValue({
    data: { payload: [{ ...service, calendar_resource_ids: [4, 5] }] },
  });
  CalendarBooking.availability.mockImplementation(
    ({ calendar_resource_id: id }) =>
      id === 5
        ? new Promise(resolve => {
            finishSlow = resolve;
          })
        : Promise.resolve({ data: { payload: [slot] } })
  );
  const wrapper = await render();
  expect(wrapper.vm.$.setupState.slots).toEqual([slot]);
  expect(
    wrapper
      .findAllComponents({ name: 'Button' })
      .some(button => button.props('label').endsWith(' 10:00'))
  ).toBe(true);
  expect(wrapper.text()).toContain('APPOINTMENTS_SETUP.LOADING_TIMES');
  finishSlow({ data: { payload: [], unavailable_calendar_ids: [5] } });
  await flushPromises();
  expect(wrapper.vm.$.setupState.slots).toEqual([slot]);
  expect(wrapper.text()).toContain('APPOINTMENTS_SETUP.TIMES_ERROR');
});
it('continues searching for one person while another first range is pending', async () => {
  let finishSlow;
  CalendarResourcesAPI.get.mockResolvedValue({
    data: { payload: [person, { ...person, id: 5 }] },
  });
  CalendarServicesAPI.get.mockResolvedValue({
    data: { payload: [{ ...service, calendar_resource_ids: [4, 5] }] },
  });
  CalendarBooking.availability.mockImplementation(
    ({ calendar_resource_id: id, from }) => {
      if (id === 5)
        return new Promise(resolve => {
          finishSlow = resolve;
        });
      return Promise.resolve({
        data: { payload: from.startsWith('2030-01-15') ? [] : [slot] },
      });
    }
  );
  const wrapper = await render();
  expect(wrapper.vm.$.setupState.slots).toEqual([slot]);
  expect(finishSlow).toBeDefined();
  finishSlow({ data: { payload: [], unavailable_calendar_ids: [5] } });
  await flushPromises();
});

it('keeps moving requests within seven elapsed days across the end of daylight saving time', async () => {
  accountTimezone.value = 'America/New_York';
  CalendarAPI.getEventAvailability.mockClear();
  CalendarAPI.getEventAvailability.mockResolvedValue({ data: { payload: [] } });
  await render({
    date: '2030-10-27',
    event: {
      id: 'event-dst',
      connection_id: 1,
      calendar_id: 'ana',
      start: '2030-10-27T09:00:00-04:00',
      end: '2030-10-27T09:30:00-04:00',
    },
  });
  const queries = CalendarAPI.getEventAvailability.mock.calls.map(
    ([query]) => query
  );
  expect(queries.length).toBeGreaterThan(1);
  expect(
    queries.every(
      query => new Date(query.to) - new Date(query.from) <= 7 * 86400000
    )
  ).toBe(true);
  expect(queries.at(-1).to).toBe('2030-11-26T05:00:00.000Z');
});
