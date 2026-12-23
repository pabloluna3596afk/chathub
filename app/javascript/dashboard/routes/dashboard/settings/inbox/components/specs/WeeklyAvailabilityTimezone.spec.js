import { flushPromises, shallowMount } from '@vue/test-utils';
import WeeklyAvailability from '../WeeklyAvailability.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/components/widgets/WootWriter/Editor.vue', () => ({
  default: { template: '<div />' },
}));

describe('working hours timezone round trip', () => {
  const dispatch = vi.fn();
  const mountPage = timezone =>
    shallowMount(WeeklyAvailability, {
      props: {
        inbox: {
          id: 42,
          timezone,
          working_hours_enabled: true,
          working_hours: [],
        },
      },
      global: {
        stubs: { SettingsFieldSection: { template: '<div><slot /></div>' } },
        mocks: {
          $t: key => key,
          $store: {
            getters: { 'inboxes/getUIFlags': { isUpdating: false } },
            dispatch,
          },
        },
      },
    });

  beforeEach(() => dispatch.mockResolvedValue());

  it.each(['UTC', 'Etc/UTC', 'Etc/GMT+5', 'Pacific/Chatham'])(
    'keeps %s when saving other settings',
    async timezone => {
      const wrapper = mountPage(timezone);
      await flushPromises();
      expect(wrapper.findComponent(ComboBox).props('modelValue')).toBe(
        timezone
      );
      await wrapper.get('form').trigger('submit');
      await flushPromises();
      expect(dispatch).toHaveBeenCalledWith(
        'inboxes/updateInbox',
        expect.objectContaining({ timezone })
      );
    }
  );

  it('saves an explicitly selected timezone and reloads another inbox value', async () => {
    const wrapper = mountPage('UTC');
    await flushPromises();
    await wrapper
      .findComponent(ComboBox)
      .vm.$emit('update:modelValue', 'Asia/Kolkata');
    await wrapper.get('form').trigger('submit');
    expect(dispatch).toHaveBeenCalledWith(
      'inboxes/updateInbox',
      expect.objectContaining({ timezone: 'Asia/Kolkata' })
    );
    await wrapper.setProps({
      inbox: {
        id: 43,
        timezone: 'Pacific/Chatham',
        working_hours_enabled: true,
      },
    });
    expect(wrapper.findComponent(ComboBox).props('modelValue')).toBe(
      'Pacific/Chatham'
    );
  });
});
