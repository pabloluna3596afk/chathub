import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import components from 'dashboard/i18n/locale/en/components.json';
import LoadErrorNotice from './LoadErrorNotice.vue';

describe('LoadErrorNotice', () => {
  it('localizes its default retry label', () => {
    const i18n = createI18n({
      legacy: false,
      locale: 'en',
      messages: {
        en: components,
      },
    });
    const wrapper = mount(LoadErrorNotice, {
      props: { title: 'Could not load' },
      global: { plugins: [i18n], stubs: { Icon: true } },
    });

    expect(wrapper.get('button').text()).toBe('Retry');
    wrapper.unmount();
  });
});
