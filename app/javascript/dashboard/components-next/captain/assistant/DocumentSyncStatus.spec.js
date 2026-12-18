import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/integrations.json';
import es from 'dashboard/i18n/locale/es/integrations.json';
import DocumentSyncStatus from './DocumentSyncStatus.vue';

vi.mock('shared/composables/useExactTimestamp', () => ({
  useExactTimestamp: () => String,
}));

const tooltip = {
  mounted(el, binding) {
    el.dataset.tooltip = binding.value.content;
  },
  updated(el, binding) {
    el.dataset.tooltip = binding.value.content;
  },
};

it.each(['en', 'es'])(
  'shows the actual synchronization error in the %s tooltip and updates it after retry',
  async locale => {
    const messages = { en, es };
    const wrapper = mount(DocumentSyncStatus, {
      props: { status: 'failed', errorCode: 'not_found' },
      global: {
        plugins: [createI18n({ legacy: false, locale, messages })],
        directives: { tooltip },
        stubs: { Icon: true, Button: true, Spinner: true },
      },
    });
    expect(wrapper.element.dataset.tooltip).toBe(
      messages[locale].CAPTAIN.DOCUMENTS.SYNC_ERRORS.NOT_FOUND
    );
    expect(wrapper.text()).toBe(
      messages[locale].CAPTAIN.DOCUMENTS.SYNC_STATUS.FAILED
    );
    await wrapper.setProps({ errorCode: 'access_denied' });
    expect(wrapper.element.dataset.tooltip).toBe(
      messages[locale].CAPTAIN.DOCUMENTS.SYNC_ERRORS.ACCESS_DENIED
    );
    wrapper.unmount();
  }
);
