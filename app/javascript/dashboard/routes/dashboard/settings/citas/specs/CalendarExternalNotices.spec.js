import { shallowMount, flushPromises } from '@vue/test-utils';
import CalendarExternalNotices from '../CalendarExternalNotices.vue';
import CalendarBooking from 'dashboard/api/integrations/calendarBooking';
import ToggleSwitch from 'dashboard/components-next/switch/Switch.vue';

vi.mock('dashboard/api/integrations/calendarBooking', () => ({
  default: { externalNotices: vi.fn(), updateExternalNotices: vi.fn() },
}));
vi.mock('dashboard/composables/useCalendarTime', () => ({
  useCalendarTime: () => ({ timezoneLabel: 'America/Guayaquil' }),
}));
const response = () => ({
  settings: {
    external_inbox_id: 2,
    external_notices_enabled: false,
    external_paid_templates: false,
    external_daily_agenda: false,
    external_daily_agenda_minute: 420,
  },
  inboxes: [{ id: 2, name: 'Ventas' }],
  cost_notice: 'Meta cobra las plantillas',
  drafts: [
    {
      name: 'booking',
      kind: 'booking',
      status: 'NOT_SUBMITTED',
      components: [
        {
          type: 'BODY',
          text: 'Nueva cita {{1}}',
          example: {
            body_text: [['Destinatario', 'Consulta', '28/12/2026', '10:00']],
          },
        },
      ],
    },
  ],
});
const mountPanel = async () => {
  const wrapper = shallowMount(CalendarExternalNotices, {
    global: {
      stubs: {
        Dialog: { template: '<div><slot /></div>', methods: { open() {} } },
      },
    },
  });
  wrapper.vm.open({
    id: 4,
    name: 'Ana',
    phone_number: '+593991234567',
    active: true,
  });
  await flushPromises();
  return wrapper;
};

describe('external notice settings', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    CalendarBooking.externalNotices.mockResolvedValue({ data: response() });
  });

  it('shows off switches, the 07:00 default, the cost and prepared message', async () => {
    const wrapper = await mountPanel();
    const switches = wrapper.findAllComponents(ToggleSwitch);
    expect(switches).toHaveLength(3);
    expect(switches.every(toggle => toggle.props('modelValue') === false)).toBe(
      true
    );
    expect(
      wrapper.findComponent({ name: 'TimeField' }).props('modelValue')
    ).toBe('07:00');
    expect(wrapper.text()).toContain('Meta cobra las plantillas');
    expect(wrapper.text()).toContain('Nueva cita Ana');
    expect(wrapper.text()).not.toContain('{{1}}');
    expect(CalendarBooking.updateExternalNotices).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('saves the local hour as minutes without turning on notices', async () => {
    const updated = response();
    updated.settings.external_daily_agenda_minute = 465;
    CalendarBooking.updateExternalNotices.mockResolvedValue({ data: updated });
    const wrapper = await mountPanel();
    wrapper
      .findComponent({ name: 'TimeField' })
      .vm.$emit('update:modelValue', '07:45');
    await flushPromises();
    expect(CalendarBooking.updateExternalNotices).toHaveBeenCalledWith(4, {
      external_daily_agenda_minute: 465,
    });
    expect(
      wrapper.findComponent({ name: 'TimeField' }).props('modelValue')
    ).toBe('07:45');
    expect(wrapper.emitted('updated')).toHaveLength(1);
    wrapper.unmount();
  });

  it('keeps the persisted hour when saving fails', async () => {
    CalendarBooking.updateExternalNotices.mockRejectedValue(
      new Error('offline')
    );
    const wrapper = await mountPanel();
    wrapper
      .findComponent({ name: 'TimeField' })
      .vm.$emit('update:modelValue', '09:00');
    await flushPromises();
    expect(
      wrapper.findComponent({ name: 'TimeField' }).props('modelValue')
    ).toBe('07:00');
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    expect(wrapper.emitted('updated')).toBeUndefined();
    wrapper.unmount();
  });
});
