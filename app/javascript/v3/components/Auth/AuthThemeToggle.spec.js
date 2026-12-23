import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { LocalStorage } from 'shared/helpers/localStorage';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import auth from 'dashboard/i18n/locale/es/auth.json';
import AuthThemeToggle from './AuthThemeToggle.vue';

const mountToggle = () =>
  mount(AuthThemeToggle, {
    global: {
      plugins: [
        createI18n({ legacy: false, locale: 'es', messages: { es: auth } }),
      ],
    },
  });

describe('AuthThemeToggle', () => {
  let wrapper;
  beforeEach(() => {
    window.matchMedia = vi.fn().mockReturnValue({ matches: false });
    LocalStorage.clearAll?.();
    localStorage.clear();
    document.body.classList.remove('dark');
  });
  afterEach(() => wrapper?.unmount());

  it('is a square icon button with an accessible name and one tooltip', () => {
    wrapper = mountToggle();
    const button = wrapper.get('button');
    expect(button.attributes('aria-label')).toBe(
      auth.ONBOARDING_AUTH.THEME_DARK
    );
    expect(button.classes()).toEqual(
      expect.arrayContaining(['!size-8', 'max-md:!size-11', 'rounded-lg'])
    );
    expect(button.find('.i-lucide-moon').exists()).toBe(true);
    expect(button.find('.i-lucide-moon').classes()).toContain('size-4');
    expect(wrapper.findAll('[role="presentation"]')).toHaveLength(1);
    expect(wrapper.get('[role="presentation"]').classes()).toContain(
      'bg-black'
    );
  });

  it('toggles dark mode with the shared storage key and keeps it for the dashboard', async () => {
    wrapper = mountToggle();
    await wrapper.get('button').trigger('click');
    expect(LocalStorage.get(LOCAL_STORAGE_KEYS.COLOR_SCHEME)).toBe('dark');
    expect(document.body.classList.contains('dark')).toBe(true);
    expect(wrapper.get('button').attributes('aria-label')).toBe(
      auth.ONBOARDING_AUTH.THEME_LIGHT
    );
    expect(wrapper.find('.i-lucide-sun').exists()).toBe(true);
    await wrapper.get('button').trigger('click');
    expect(LocalStorage.get(LOCAL_STORAGE_KEYS.COLOR_SCHEME)).toBe('light');
    expect(document.body.classList.contains('dark')).toBe(false);
  });
});
