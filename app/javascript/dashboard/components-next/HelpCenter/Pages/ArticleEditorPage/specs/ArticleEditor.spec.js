import { ref } from 'vue';
import { shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/helpCenter.json';
import es from 'dashboard/i18n/locale/es/helpCenter.json';
import ArticleEditor from '../ArticleEditor.vue';

vi.mock('vue-router', () => ({ onBeforeRouteLeave: vi.fn() }));
vi.mock('dashboard/composables/store.js', () => ({
  useMapGetter: key =>
    ref(key === 'articles/uiFlags' ? () => ({ isUpdating: false }) : []),
}));
vi.mock('dashboard/components/widgets/WootWriter/FullEditor.vue', () => ({
  default: { template: '<div />' },
}));

it.each([
  ['en', 'Title'],
  ['es', 'T\u00edtulo'],
])('localizes the empty article title in %s', (locale, expected) => {
  const wrapper = shallowMount(ArticleEditor, {
    global: {
      plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
      stubs: {
        HelpCenterLayout: {
          template: '<div><slot name="content" /></div>',
        },
      },
    },
  });

  expect(
    wrapper.findComponent({ name: 'TextArea' }).attributes('placeholder')
  ).toBe(expected);
  wrapper.unmount();
});
