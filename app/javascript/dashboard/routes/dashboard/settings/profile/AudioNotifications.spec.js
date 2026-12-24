import { ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { initializeAudioAlerts } from 'dashboard/helper/scriptHelpers';
import AudioNotifications from './AudioNotifications.vue';

const mocks = vi.hoisted(() => ({ settings: null, update: vi.fn() }));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: mocks.settings,
    updateUISettings: mocks.update,
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/helper/scriptHelpers', () => ({
  initializeAudioAlerts: vi.fn(),
}));

describe('instant audio preferences', () => {
  let wrapper;
  beforeEach(() => {
    mocks.settings = ref({
      enable_audio_alerts: 'none',
      always_play_audio_alert: true,
      alert_on_conversation_assignment: false,
      alert_if_unread_assigned_conversation_exist: false,
    });
    const store = createStore({
      getters: {
        getCurrentUser: () => ({ ui_settings: mocks.settings.value }),
      },
      modules: {
        userNotificationSettings: {
          namespaced: true,
          actions: { get: vi.fn() },
        },
      },
    });
    wrapper = mount(AudioNotifications, {
      global: { plugins: [store], stubs: { AudioAlertTone: true } },
    });
  });
  afterEach(() => wrapper.unmount());

  it.each([
    ['checkbox-assigned', { enable_audio_alerts: 'assigned' }],
    [
      'checkbox-condition-conversation_assignment',
      { alert_on_conversation_assignment: true },
    ],
    ['checkbox-condition-tab_is_inactive', { always_play_audio_alert: false }],
    [
      'checkbox-condition-conversations_are_read',
      { alert_if_unread_assigned_conversation_exist: true },
    ],
  ])(
    'persists %s on activation and reports success after confirmation',
    async (id, payload) => {
      mocks.update.mockImplementation(async value => {
        mocks.settings.value = { ...mocks.settings.value, ...value };
        return true;
      });
      const control = wrapper.get(`#${id}`);
      await control.trigger('click');
      expect(mocks.update).toHaveBeenCalledWith(payload, {
        waitForServer: true,
      });
      await flushPromises();
      expect(control.attributes('aria-checked')).toBe('true');
      expect(initializeAudioAlerts).toHaveBeenCalledTimes(1);
      expect(useAlert).toHaveBeenCalledWith(
        'PROFILE_SETTINGS.FORM.API.UPDATE_SUCCESS'
      );
    }
  );

  it('restores the prior audio selection and reports a failed save', async () => {
    let finish;
    mocks.update.mockReturnValue(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    const control = wrapper.get('#checkbox-assigned');
    await control.trigger('click');
    expect(control.attributes('aria-checked')).toBe('true');
    expect(control.attributes('disabled')).toBeDefined();
    finish(false);
    await flushPromises();
    expect(control.attributes('aria-checked')).toBe('false');
    expect(control.attributes('disabled')).toBeUndefined();
    expect(initializeAudioAlerts).not.toHaveBeenCalled();
    expect(useAlert).toHaveBeenCalledWith(
      'PROFILE_SETTINGS.FORM.API.UPDATE_ERROR'
    );
  });
});
