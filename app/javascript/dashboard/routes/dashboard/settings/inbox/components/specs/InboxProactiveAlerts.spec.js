import { mount } from '@vue/test-utils';
import InboxProactiveAlerts from '../InboxProactiveAlerts.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import ComboBoxDropdown from 'dashboard/components-next/combobox/ComboBoxDropdown.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import { proactiveAlertSettings } from '../../helpers/proactiveAlerts';

describe('InboxProactiveAlerts', () => {
  const email = { id: 1, channel_type: 'Channel::Email' };
  const whatsapp = { id: 2, channel_type: 'Channel::Whatsapp' };

  it('starts off and shows no extra controls until enabled', async () => {
    const wrapper = mount(InboxProactiveAlerts, {
      props: {
        inbox: email,
        modelValue: proactiveAlertSettings(email),
        workingHoursEnabled: false,
        timezone: 'America/Guayaquil',
      },
    });
    expect(wrapper.findAllComponents(ComboBox)).toHaveLength(0);
    expect(wrapper.findAllComponents(Checkbox)).toHaveLength(1);
    expect(wrapper.text()).toContain('PROACTIVE_ALERTS.DESCRIPTION');

    await wrapper.findComponent(Checkbox).vm.$emit('update:modelValue', true);
    const settings = wrapper.emitted('update:modelValue')[0][0];
    expect(settings).toEqual({
      enabled: true,
      unanswered_minutes: 120,
      escalate: true,
    });
    await wrapper.setProps({ modelValue: settings });
    expect(wrapper.findAllComponents(ComboBox)).toHaveLength(1);
    expect(wrapper.text()).toContain('PROACTIVE_ALERTS.ANYTIME');
    expect(wrapper.text()).not.toContain('PROACTIVE_ALERTS.DESCRIPTION');
  });

  it.each([
    [whatsapp, 2],
    [{ id: 3, channel_type: 'Channel::TwilioSms', medium: 'whatsapp' }, 2],
    [{ id: 4, channel_type: 'Channel::TwilioSms', medium: 'sms' }, 1],
    [email, 1],
  ])(
    'offers the window setting only on supported WhatsApp inboxes: %o',
    (inbox, count) => {
      const wrapper = mount(InboxProactiveAlerts, {
        props: {
          inbox,
          modelValue: { ...proactiveAlertSettings(inbox), enabled: true },
          workingHoursEnabled: true,
          timezone: 'America/Guayaquil',
        },
      });
      expect(wrapper.findAllComponents(ComboBox)).toHaveLength(count);
      expect(wrapper.text()).toContain('PROACTIVE_ALERTS.SCHEDULE');
      expect(wrapper.text()).not.toContain('PROACTIVE_ALERTS.ANYTIME');
    }
  );

  it('uses only the documented numeric thresholds and preserves boolean escalation', async () => {
    const wrapper = mount(InboxProactiveAlerts, {
      props: {
        inbox: whatsapp,
        modelValue: { ...proactiveAlertSettings(whatsapp), enabled: true },
        workingHoursEnabled: true,
        timezone: 'America/Guayaquil',
      },
    });
    const [wait, window] = wrapper.findAllComponents(ComboBox);
    expect(wait.props('options').map(option => option.value)).toEqual([
      30, 60, 120, 240,
    ]);
    expect(window.props('options').map(option => option.value)).toEqual([
      60, 120, 240,
    ]);
    [wait, window].forEach(picker => {
      picker
        .findComponent(ComboBoxDropdown)
        .vm.$emit('select', { value: 120, label: '2 hours' });
    });
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
    await wait.vm.$emit('update:modelValue', 30);
    expect(wrapper.emitted('update:modelValue')[0][0].unanswered_minutes).toBe(
      30
    );
    await wrapper
      .findAllComponents(Checkbox)[1]
      .vm.$emit('update:modelValue', false);
    expect(wrapper.emitted('update:modelValue')[1][0].escalate).toBe(false);
  });

  it('uses labelled checkboxes because the choices wait for the save button', async () => {
    const wrapper = mount(InboxProactiveAlerts, {
      props: {
        inbox: whatsapp,
        modelValue: { ...proactiveAlertSettings(whatsapp), enabled: true },
        workingHoursEnabled: true,
        timezone: 'America/Guayaquil',
      },
      attachTo: document.body,
    });
    expect(wrapper.findAllComponents(Switch)).toHaveLength(0);
    expect(
      wrapper.findAll('label').map(label => label.element.control?.type)
    ).toEqual(['checkbox', 'checkbox']);
    await wrapper.findAll('label')[1].element.click();
    expect(wrapper.emitted('update:modelValue')[0][0].escalate).toBe(false);
    wrapper.unmount();
  });

  it('separates options with space and keeps the lists narrow', () => {
    const wrapper = mount(InboxProactiveAlerts, {
      props: {
        inbox: whatsapp,
        modelValue: { ...proactiveAlertSettings(whatsapp), enabled: true },
        workingHoursEnabled: true,
        timezone: 'America/Guayaquil',
      },
    });
    expect(wrapper.html()).not.toMatch(/divide-y|border-t/);
    wrapper.findAllComponents(ComboBox).forEach(picker => {
      expect(picker.element.parentElement.classList).toContain('w-36');
    });
  });

  it('disables controls while the inbox is saving', () => {
    const wrapper = mount(InboxProactiveAlerts, {
      props: {
        inbox: whatsapp,
        modelValue: { ...proactiveAlertSettings(whatsapp), enabled: true },
        workingHoursEnabled: false,
        timezone: 'America/Guayaquil',
        disabled: true,
      },
    });
    expect(
      wrapper
        .findAllComponents(Checkbox)
        .every(control => control.props('disabled'))
    ).toBe(true);
    expect(
      wrapper
        .findAllComponents(ComboBox)
        .every(control => control.props('disabled'))
    ).toBe(true);
  });
});
