import { flushPromises, mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import API from 'dashboard/api/userNotificationSettings';
import notificationSettings from 'dashboard/store/modules/userNotificationSettings';
import NotificationPreferences from './NotificationPreferences.vue';

vi.mock('dashboard/api/userNotificationSettings', () => ({
  default: { get: vi.fn(), update: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/helper/pushHelper.js', () => ({
  hasPushPermissions: () => false,
  requestPushPermissions: vi.fn(),
  verifyServiceWorkerExistence: vi.fn(),
}));

describe('instant notification preferences', () => {
  const record = {
    selected_email_flags: [],
    selected_push_flags: [],
  };
  let wrapper;

  beforeEach(async () => {
    API.get.mockResolvedValue({ data: record });
    const store = createStore({
      getters: { getCurrentAccountId: () => 1 },
      modules: {
        accounts: {
          namespaced: true,
          getters: { isFeatureEnabledonAccount: () => () => false },
        },
        userNotificationSettings: {
          ...notificationSettings,
          state: () => ({ record: { ...record }, uiFlags: {} }),
        },
      },
    });
    wrapper = mount(NotificationPreferences, {
      global: { plugins: [store], stubs: { FluentIcon: true } },
    });
    await flushPromises();
  });

  afterEach(() => wrapper.unmount());

  it.each([0, 1, 2, 3])(
    'saves desktop channel switch %s on click without submitting',
    async index => {
      API.update.mockImplementation(
        async ({ notification_settings: value }) => ({
          data: value,
        })
      );
      const control = wrapper.findAll('[role=switch]')[index];
      expect(control.attributes('aria-label')).toContain('PROFILE_SETTINGS');
      await control.trigger('click');
      expect(API.update).toHaveBeenCalledTimes(1);
      await flushPromises();
      expect(control.attributes('aria-checked')).toBe('true');
      expect(useAlert).toHaveBeenCalledWith(
        'PROFILE_SETTINGS.FORM.API.UPDATE_SUCCESS'
      );
      expect(wrapper.find('form').exists()).toBe(false);
    }
  );

  it('blocks duplicate writes while pending and restores both channels on failure', async () => {
    let rejectUpdate;
    API.update.mockReturnValue(
      new Promise((resolve, reject) => {
        rejectUpdate = reject;
      })
    );
    const control = wrapper.get('[role=switch]');
    await control.trigger('click');
    expect(control.attributes('aria-checked')).toBe('true');
    expect(control.attributes('disabled')).toBeDefined();
    await wrapper.findAll('[role=switch]')[1].trigger('click');
    expect(API.update).toHaveBeenCalledTimes(1);
    rejectUpdate(new Error('Unavailable'));
    await flushPromises();
    expect(control.attributes('aria-checked')).toBe('false');
    expect(control.attributes('disabled')).toBeUndefined();
    expect(useAlert).toHaveBeenCalledWith(
      'PROFILE_SETTINGS.FORM.API.UPDATE_ERROR'
    );
    expect(useAlert).not.toHaveBeenCalledWith(
      'PROFILE_SETTINGS.FORM.API.UPDATE_SUCCESS'
    );
  });

  it.each(['email', 'push'])(
    'saves the mobile %s switch immediately',
    async type => {
      API.update.mockImplementation(
        async ({ notification_settings: value }) => ({ data: value })
      );
      const control = wrapper.get(`#${type}_conversation_creation`);
      await control.trigger('click');
      expect(API.update).toHaveBeenCalledWith({
        notification_settings: {
          selected_email_flags:
            type === 'email' ? ['email_conversation_creation'] : [],
          selected_push_flags:
            type === 'push' ? ['push_conversation_creation'] : [],
        },
      });
      await flushPromises();
      expect(control.attributes('aria-checked')).toBe('true');
    }
  );
});
