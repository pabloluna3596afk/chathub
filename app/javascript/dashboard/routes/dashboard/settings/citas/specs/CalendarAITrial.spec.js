import { shallowMount, flushPromises } from '@vue/test-utils';
import CalendarAITrial from '../CalendarAITrial.vue';
import CalendarBooking from 'dashboard/api/integrations/calendarBooking';

vi.mock('dashboard/api/integrations/calendarBooking', () => ({
  default: { previewAI: vi.fn() },
}));
vi.mock('dashboard/composables/useCalendarTime', () => ({
  useCalendarTime: () => ({
    todayKey: () => '2030-01-15',
    weekBoundsIso: day => ({
      timeMin: `${day}T00:00:00-05:00`,
      timeMax: '2030-01-16T00:00:00-05:00',
    }),
    formatEventWhen: value => value,
    timezoneLabel: 'America/Guayaquil',
  }),
}));

describe('appointment trial', () => {
  beforeEach(() => vi.clearAllMocks());

  it('asks one question, then uses the returned slot and describes a booking without writing it', async () => {
    CalendarBooking.previewAI
      .mockResolvedValueOnce({
        data: { question: 'service', options: [{ id: 8, name: 'Consulta' }] },
      })
      .mockResolvedValueOnce({
        data: {
          selection: { calendar_service_id: 8 },
          slots: [{ start: '2030-01-15T10:00:00-05:00' }],
        },
      })
      .mockResolvedValueOnce({ data: { would_do: 'Agendaría Consulta' } });
    const wrapper = shallowMount(CalendarAITrial, {
      props: { calendarId: 5 },
      global: { renderStubDefaultSlot: true },
    });
    await wrapper.findComponent({ name: 'Button' }).vm.$emit('click');
    await flushPromises();
    const choice = wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.text().includes('Consulta'));
    await choice.vm.$emit('click');
    await flushPromises();
    const slot = wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label')?.includes('10:00'));
    await slot.vm.$emit('click');
    await flushPromises();
    expect(CalendarBooking.previewAI).toHaveBeenLastCalledWith(
      expect.objectContaining({
        calendar_id: 5,
        calendar_service_id: 8,
        start: '2030-01-15T10:00:00-05:00',
      }),
      { signal: expect.any(AbortSignal) }
    );
    expect(wrapper.text()).toContain('Agendaría Consulta');
    wrapper.unmount();
  });

  it('drops a late response after the day changes', async () => {
    let resolve;
    CalendarBooking.previewAI.mockReturnValue(
      new Promise(done => {
        resolve = done;
      })
    );
    const wrapper = shallowMount(CalendarAITrial, { props: { calendarId: 5 } });
    await wrapper.findComponent({ name: 'Button' }).vm.$emit('click');
    await wrapper
      .findComponent({ name: 'DateField' })
      .vm.$emit('update:modelValue', '2030-01-17');
    resolve({
      data: { question: 'service', options: [{ id: 8, name: 'OLD' }] },
    });
    await flushPromises();
    expect(wrapper.text()).not.toContain('OLD');
    expect(wrapper.find('[role="log"]').exists()).toBe(false);
    wrapper.unmount();
  });

  it('shows an error and allows restarting after a failed lookup', async () => {
    CalendarBooking.previewAI.mockRejectedValue(new Error('offline'));
    const wrapper = shallowMount(CalendarAITrial, { props: { calendarId: 5 } });
    await wrapper.findComponent({ name: 'Button' }).vm.$emit('click');
    await flushPromises();
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    await wrapper.findComponent({ name: 'Button' }).vm.$emit('click');
    await flushPromises();
    expect(CalendarBooking.previewAI).toHaveBeenCalledTimes(2);
    wrapper.unmount();
  });
});
