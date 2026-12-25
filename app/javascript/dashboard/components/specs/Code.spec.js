import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/components.json';
import Code from '../Code.vue';

const mountCode = props =>
  mount(Code, {
    props,
    global: {
      plugins: [createI18n({ legacy: false, locale: 'en', messages: { en } })],
      stubs: {
        highlightjs: { props: ['code'], template: '<pre>{{ code }}</pre>' },
      },
    },
  });

describe('Code', () => {
  it('keeps the copy button beside a single line so the text stays whole', () => {
    const url = 'https://chat.example.com/webhooks/line/1234567890';
    const wrapper = mountCode({ script: url });
    expect(wrapper.get('pre').text()).toBe(url);
    expect(wrapper.classes()).toContain('flex');
    expect(wrapper.find('.absolute').exists()).toBe(false);
  });

  it('floats the actions over a block of code', () => {
    const wrapper = mountCode({ script: '<script>\n  run();\n</script>' });
    expect(wrapper.classes()).toContain('relative');
    expect(wrapper.find('.absolute').exists()).toBe(true);
  });
});
