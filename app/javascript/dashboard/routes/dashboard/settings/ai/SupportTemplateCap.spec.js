import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import { createI18n } from 'vue-i18n';
import SupportTemplateCap from './SupportTemplateCap.vue';
import en from 'dashboard/i18n/locale/en/generalSettings.json';
import settingsEn from 'dashboard/i18n/locale/en/settings.json';

const { updateAccount, dispatch, admin } = vi.hoisted(() => ({
  updateAccount: vi.fn(),
  dispatch: vi.fn(),
  admin: { value: true },
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: ref({ captain_template_cap: { cap: 50, used: 3 } }),
    accountId: ref(1),
    updateAccount,
  }),
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: ref(admin.value) }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const render = () =>
  mount(SupportTemplateCap, {
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...en, ...settingsEn } },
        }),
      ],
    },
  });
const saveButton = wrapper => wrapper.find('button');

describe('daily template maximum', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    dispatch.mockResolvedValue({ captain_template_cap: { cap: 50, used: 3 } });
    admin.value = true;
  });

  it('shows the day so far and hides Save until the number changes', async () => {
    const wrapper = render();
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('accounts/get', { accountId: 1 });
    expect(wrapper.text()).toContain('Today: 3 of 50');
    expect(saveButton(wrapper).exists()).toBe(false);
  });

  it('saves an integer account setting', async () => {
    const wrapper = render();
    await flushPromises();
    await wrapper.get('input').setValue('73');
    await saveButton(wrapper).trigger('click');
    await flushPromises();
    expect(updateAccount).toHaveBeenCalledWith({
      captain_template_daily_cap: 73,
    });
  });

  it.each(['', -1, 1.5, 10001])('rejects %s before saving', async value => {
    const wrapper = render();
    await flushPromises();
    await wrapper.get('input').setValue(String(value));
    expect(saveButton(wrapper).attributes('disabled')).toBeDefined();
    expect(wrapper.get('[role="alert"]').exists()).toBe(true);
    await wrapper.vm.save?.();
    expect(updateAccount).not.toHaveBeenCalled();
  });

  it('shows save failures inline', async () => {
    updateAccount.mockRejectedValueOnce(new Error());
    const wrapper = render();
    await flushPromises();
    await wrapper.get('input').setValue('60');
    await saveButton(wrapper).trigger('click');
    await flushPromises();
    expect(wrapper.get('[role="alert"]').exists()).toBe(true);
  });

  it('is for administrators only', () => {
    admin.value = false;
    expect(render().find('[data-testid="support-template-cap"]').exists()).toBe(
      false
    );
  });
});
