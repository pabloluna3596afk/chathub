import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import CalendarSettingsForm from '../CalendarSettingsForm.vue';
import setup from 'dashboard/i18n/locale/en/appointmentsSetup.json';

vi.mock('dashboard/api/integrations/calendarBooking', () => ({
  CalendarResourcesAPI: { create: vi.fn(), update: vi.fn() },
  CalendarSchedulesAPI: { update: vi.fn() },
}));

const noticesOpen = vi.fn();
const person = overrides => ({
  id: 7,
  name: 'Ana',
  kind: 'external',
  user_id: null,
  phone_number: '+593999999999',
  email: '',
  active: true,
  ...overrides,
});
const mountForm = resources =>
  mount(CalendarSettingsForm, {
    props: {
      calendar: { id: 5, summary: 'Clinic', is_enabled: true },
      resources,
      agents: [],
      connection: { id: 3, email: 'clinic@local.test' },
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          missingWarn: false,
          fallbackWarn: false,
          messages: { en: setup },
        }),
      ],
      stubs: {
        SettingsFieldSection: { template: '<section><slot /></section>' },
        Input: true,
        ComboBox: true,
        Checkbox: true,
        CalendarExternalNotices: {
          template: '<div data-notices />',
          methods: { open: noticesOpen },
        },
      },
    },
  });

describe('calendar settings external notices', () => {
  beforeEach(() => vi.clearAllMocks());

  it('opens the notices of a saved external person', async () => {
    const wrapper = mountForm([person()]);
    const button = wrapper
      .findAllComponents({ name: 'Button' })
      .find(item => item.props('label') === 'Provider notices');
    expect(button).toBeTruthy();
    await button.vm.$emit('click');
    expect(noticesOpen).toHaveBeenCalledWith(
      expect.objectContaining({ id: 7, name: 'Ana', active: true })
    );
    wrapper.unmount();
  });

  it('offers no notices for team members or people not saved yet', () => {
    const team = mountForm([person({ kind: 'team', user_id: 4 })]);
    expect(team.text()).not.toContain('Provider notices');
    team.unmount();
    const unsaved = mountForm([person({ id: null })]);
    expect(unsaved.text()).not.toContain('Provider notices');
    unsaved.unmount();
  });
});
