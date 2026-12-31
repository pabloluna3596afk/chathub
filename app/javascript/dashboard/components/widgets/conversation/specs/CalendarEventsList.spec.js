import { flushPromises, shallowMount } from '@vue/test-utils';
import CalendarEventsList from '../CalendarEventsList.vue';
import { ref } from 'vue';

const { getConversationEvents, getConnections, getContactEvents } = vi.hoisted(
  () => ({
    getConversationEvents: vi.fn(),
    getConnections: vi.fn(),
    getContactEvents: vi.fn(),
  })
);

vi.mock('dashboard/api/integrations/calendar', () => ({
  default: {
    getConversationEvents,
    getContactEvents,
    getConnections,
    getCalendars: vi.fn(),
  },
}));

vi.mock('dashboard/helper/useCalendarCancelledVisibility', () => ({
  useCalendarCancelledVisibility: () => ({ showCancelled: ref(true) }),
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountId: ref(1),
    currentAccount: ref({ calendar_timezone: 'America/Guayaquil' }),
  }),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: { value: 'es' } }),
}));

const future = days => new Date(Date.now() + days * 86400000).toISOString();

const events = [
  {
    id: 'next',
    summary: 'PrÃ³xima',
    start: future(2),
    end: future(2),
    creator: { type: 'captain', name: 'Aurora' },
  },
  { id: 'old', summary: 'Vieja', start: future(-5), end: future(-5) },
  {
    id: 'gone',
    summary: 'Cancelada',
    start: future(3),
    end: future(3),
    deleted: true,
  },
];

describe('CalendarEventsList', () => {
  it('shows its own error once, or stays quiet (never "no appointments") when the card already shows it', async () => {
    getConnections.mockResolvedValue({ data: { payload: [] } });
    getConversationEvents.mockRejectedValue(new Error('boom'));
    const mountList = errorShownElsewhere =>
      shallowMount(CalendarEventsList, {
        props: { conversationId: 1, errorShownElsewhere },
        global: {
          mocks: { $t: key => key },
          stubs: { EventModal: true },
        },
      });
    const alone = mountList(false);
    await flushPromises();
    expect(alone.text()).toContain('CONVERSATION_SIDEBAR.CALENDAR.LOAD_ERROR');
    const withCard = mountList(true);
    await flushPromises();
    expect(withCard.text()).not.toContain(
      'CONVERSATION_SIDEBAR.CALENDAR.LOAD_ERROR'
    );
    expect(withCard.text()).not.toContain(
      'CONVERSATION_SIDEBAR.CALENDAR.EMPTY'
    );
    getConversationEvents.mockResolvedValue({ data: { payload: [] } });
    await withCard.vm.refresh();
    expect(withCard.text()).toContain('CONVERSATION_SIDEBAR.CALENDAR.EMPTY');
  });

  it('splits upcoming from past, and keeps the past minimal', async () => {
    getConnections.mockResolvedValue({ data: { payload: [] } });
    getConversationEvents.mockResolvedValue({ data: { payload: events } });

    const wrapper = shallowMount(CalendarEventsList, {
      props: { conversationId: 1 },
      global: {
        mocks: { $t: key => key },
        stubs: { EventModal: true },
      },
    });
    await flushPromises();

    expect(wrapper.emitted('countChange')).toEqual([[3]]);
    const headings = wrapper.findAll('h5').map(item => item.text());
    expect(headings).toEqual([
      'CONVERSATION_SIDEBAR.CALENDAR.UPCOMING',
      'CONVERSATION_SIDEBAR.CALENDAR.PAST',
    ]);
    const [upcoming, past] = wrapper.findAll('section');
    expect(upcoming.text()).not.toContain('America/Guayaquil');
    expect(upcoming.text()).toContain('PrÃ³xima');
    expect(
      upcoming.findComponent({ name: 'AppointmentCreatorAvatar' }).exists()
    ).toBe(true);
    expect(past.text()).toContain('Vieja');
    expect(past.text()).toContain('CONVERSATION_SIDEBAR.CALENDAR.PAST_BADGE');
    expect(past.text()).toContain('Cancelada');
    expect(past.text()).not.toContain('PrÃ³xima');
    wrapper
      .findComponent({ name: 'EventModal' })
      .vm.$emit('saved', { id: 'gone', deleted: true });
    await flushPromises();
    expect(wrapper.emitted('saved')[0]).toEqual([
      { id: 'gone', deleted: true },
    ]);
  });
});

it.each([true, false])(
  'passes notifyByDefault=%s only for creation defaults',
  async notifyByDefault => {
    let resolveConnections;
    getConnections.mockImplementation(
      () =>
        new Promise(resolve => {
          resolveConnections = resolve;
        })
    );
    getConversationEvents.mockResolvedValue({ data: { payload: [] } });
    const open = vi.fn();
    const wrapper = shallowMount(CalendarEventsList, {
      props: {
        conversationId: 9,
        contactId: 7,
        contactName: 'Ana',
        contactEmail: 'ana@lumbreandina.com',
        contactPhoneNumber: '+593999888777',
        notifyByDefault,
      },
      global: {
        mocks: { $t: key => key },
        stubs: { EventModal: { template: '<div />', methods: { open } } },
      },
    });
    await flushPromises();
    expect(wrapper.emitted('countChange').at(-1)).toEqual([0]);
    const opening = wrapper.vm.openCreate();
    resolveConnections({ data: { payload: [{ id: 3, provider: 'google' }] } });
    await opening;
    expect(open).toHaveBeenCalledWith({
      defaults: {
        connectionId: '3',
        conversationId: 9,
        contactId: 7,
        contactName: 'Ana',
        contactEmail: 'ana@lumbreandina.com',
        contactPhoneNumber: '+593999888777',
        sendToContact: notifyByDefault,
      },
    });
    await wrapper.vm.openEvent(events[0]);
    expect(open).toHaveBeenLastCalledWith({
      event: events[0],
      defaults: {
        conversationId: 9,
        contactId: 7,
        contactName: 'Ana',
        contactEmail: 'ana@lumbreandina.com',
        contactPhoneNumber: '+593999888777',
      },
    });
    getConversationEvents.mockResolvedValue({ data: { payload: events } });
    await wrapper.vm.refresh();
    await flushPromises();
    expect(wrapper.emitted('countChange').at(-1)).toEqual([3]);
    wrapper.unmount();
  }
);

it('opens a contact appointment using its own conversation instead of the latest chat', async () => {
  getConnections.mockResolvedValue({ data: { payload: [] } });
  getContactEvents.mockResolvedValue({ data: { payload: [] } });
  const open = vi.fn();
  const wrapper = shallowMount(CalendarEventsList, {
    props: { contactView: true, contactId: 7, conversationId: 9 },
    global: {
      mocks: { $t: key => key },
      stubs: { EventModal: { template: '<div />', methods: { open } } },
    },
  });
  await flushPromises();
  const event = { ...events[0], read_only: false, conversation: { id: 42 } };
  wrapper.vm.openEvent(event);
  expect(open).toHaveBeenLastCalledWith(
    expect.objectContaining({
      defaults: expect.objectContaining({ conversationId: 42 }),
    })
  );
  wrapper.vm.openEvent({ ...event, conversation: null });
  expect(open).toHaveBeenLastCalledWith(
    expect.objectContaining({
      defaults: expect.objectContaining({ conversationId: null }),
    })
  );
  wrapper.unmount();
});

it('shows a retry for failed connections and keeps a disconnected calendar distinct from empty events', async () => {
  getConnections.mockRejectedValueOnce(new Error('offline'));
  getContactEvents.mockResolvedValue({ data: { payload: [] } });
  const wrapper = shallowMount(CalendarEventsList, {
    props: { contactView: true, contactId: 7 },
    global: { mocks: { $t: key => key } },
  });
  await flushPromises();
  expect(wrapper.text()).toContain('SIDEBAR.CALENDAR_PAGE.LOAD_ERROR');
  getConnections.mockResolvedValueOnce({ data: { payload: [] } });
  await wrapper.vm.loadConnections();
  await flushPromises();
  expect(wrapper.text()).toContain(
    'CONTACTS_LAYOUT.DETAILS.NO_CALENDAR_CONNECTION'
  );
  expect(wrapper.text()).not.toContain('SIDEBAR.CALENDAR_PAGE.LOAD_ERROR');
  wrapper.unmount();
});
