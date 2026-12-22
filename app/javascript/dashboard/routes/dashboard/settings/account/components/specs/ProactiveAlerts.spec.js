import { mount, flushPromises } from '@vue/test-utils';
import ProactiveAlerts from '../ProactiveAlerts.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';

const { account, updateAccount, alert } = vi.hoisted(() => ({
  account: { value: null },
  updateAccount: vi.fn(),
  alert: vi.fn(),
}));

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: account, updateAccount }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: alert }));

describe('ProactiveAlerts', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    account.value = {
      reporting_timezone: 'America/Guayaquil',
      settings: {
        proactive_alerts: {
          enabled: false,
          whatsapp_window_minutes: 120,
          unanswered_hours: 2,
          escalate: true,
          start_hour: 9,
          end_hour: 18,
          working_days: [1, 2, 3, 4, 5],
        },
      },
    };
  });

  it('starts disabled and changing the form does not save automatically', async () => {
    const wrapper = mount(ProactiveAlerts);
    expect(wrapper.get('fieldset').attributes('disabled')).toBeDefined();

    await wrapper.findComponent(Switch).vm.$emit('update:modelValue', true);

    expect(wrapper.get('fieldset').attributes('disabled')).toBeUndefined();
    expect(updateAccount).not.toHaveBeenCalled();
    expect(account.value.settings.proactive_alerts.enabled).toBe(false);
  });

  it('sends numeric fields and day numbers through the existing account update', async () => {
    const wrapper = mount(ProactiveAlerts);
    await wrapper.findComponent(Switch).vm.$emit('update:modelValue', true);
    await wrapper.findComponent(Input).vm.$emit('update:modelValue', '90');
    const selects = wrapper.findAll('select');
    expect(selects[0].find('option[value="9"]').text()).toBe('09:00');
    expect(selects[1].find('option[value="18"]').text()).toBe('18:00');
    await selects[0].setValue('10');
    await selects[1].setValue('19');
    await wrapper.get('form').trigger('submit');
    await flushPromises();

    expect(updateAccount).toHaveBeenCalledWith(
      {
        proactive_alerts: expect.objectContaining({
          enabled: true,
          whatsapp_window_minutes: 90,
          start_hour: 10,
          end_hour: 19,
          working_days: [1, 2, 3, 4, 5],
        }),
      },
      { silent: true }
    );
    expect(alert).toHaveBeenCalledWith('PROACTIVE_ALERTS.SAVED');
  });

  it('can disable alerts without saving unfinished numeric edits', async () => {
    const wrapper = mount(ProactiveAlerts);
    await wrapper.get('form').trigger('submit');
    await flushPromises();

    expect(updateAccount).toHaveBeenCalledWith(
      { proactive_alerts: { enabled: false } },
      { silent: true }
    );
  });

  it('shows an error and retains edited values when saving fails', async () => {
    updateAccount.mockRejectedValueOnce(new Error('422'));
    const wrapper = mount(ProactiveAlerts);
    await wrapper.findComponent(Switch).vm.$emit('update:modelValue', true);
    await wrapper.get('form').trigger('submit');
    await flushPromises();

    expect(alert).toHaveBeenCalledWith('PROACTIVE_ALERTS.ERROR');
    expect(wrapper.findComponent(Switch).props('modelValue')).toBe(true);
    expect(
      wrapper.get('button[type="submit"]').attributes('disabled')
    ).toBeUndefined();
  });
});
