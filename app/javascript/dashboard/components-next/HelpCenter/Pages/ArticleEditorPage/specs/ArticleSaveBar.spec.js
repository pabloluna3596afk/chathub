import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import ArticleEditor from '../ArticleEditor.vue';
import ArticleEditorControls from '../ArticleEditorControls.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/store.js', () => ({
  useMapGetter: key =>
    ref(key === 'articles/uiFlags' ? () => ({ isUpdating: false }) : []),
}));

const article = {
  id: 7,
  title: 'Original',
  content: 'Texto original',
  slug: '1234567890-original',
  author: { id: 1 },
  category: { id: 2 },
};

it('stages title and properties in one save and keeps the draft after failure', async () => {
  const persist = vi.fn().mockResolvedValueOnce(false).mockResolvedValue(true);
  const wrapper = shallowMount(ArticleEditor, {
    props: { article, persist },
    global: {
      renderStubDefaultSlot: true,
      stubs: {
        HelpCenterLayout: {
          template:
            '<div><slot name="header-actions" /><slot name="content" /></div>',
        },
        FullEditor: {
          name: 'FullEditor',
          props: ['modelValue'],
          methods: { hasPendingUploads: () => false },
          template: '<div />',
        },
      },
    },
  });
  expect(wrapper.findComponent(SaveBar).props('hasChanges')).toBe(false);
  wrapper.findComponent(TextArea).vm.$emit('update:modelValue', 'Editado');
  wrapper.findComponent(ArticleEditorControls).vm.$emit('saveArticle', {
    meta: { title: 'Buscar', description: '', tags: [] },
  });
  await flushPromises();
  expect(persist).not.toHaveBeenCalled();
  expect(wrapper.findComponent(SaveBar).props('hasChanges')).toBe(true);
  wrapper.findComponent(SaveBar).vm.$emit('save');
  await flushPromises();
  expect(wrapper.findComponent(TextArea).props('modelValue')).toBe('Editado');
  expect(wrapper.findComponent(SaveBar).props('hasChanges')).toBe(true);
  expect(wrapper.findComponent(SaveBar).props('error')).toBeTruthy();
  wrapper.findComponent(SaveBar).vm.$emit('save');
  await flushPromises();
  expect(persist).toHaveBeenLastCalledWith(
    expect.objectContaining({
      title: 'Editado',
      content: 'Texto original',
      meta: { title: 'Buscar', description: '', tags: [] },
    })
  );
  expect(wrapper.findComponent(SaveBar).props('hasChanges')).toBe(false);
  wrapper.unmount();
});

it('clears the bar on manual reversal and restores all staged properties on discard', async () => {
  const wrapper = shallowMount(ArticleEditor, {
    props: { article, persist: vi.fn() },
    global: {
      stubs: {
        HelpCenterLayout: { template: '<div><slot name="content" /></div>' },
      },
    },
  });
  const title = wrapper.findComponent(TextArea);
  title.vm.$emit('update:modelValue', 'Otro');
  title.vm.$emit('update:modelValue', 'Original');
  await flushPromises();
  expect(wrapper.findComponent(SaveBar).props('hasChanges')).toBe(false);
  wrapper
    .findComponent(ArticleEditorControls)
    .vm.$emit('saveArticle', { slug: '1234567890-nuevo', author_id: 3 });
  await flushPromises();
  wrapper.findComponent(SaveBar).vm.$emit('discard');
  await flushPromises();
  expect(
    wrapper.findComponent(ArticleEditorControls).props('article').slug
  ).toBe(article.slug);
  expect(wrapper.findComponent(SaveBar).props('hasChanges')).toBe(false);
  wrapper.unmount();
});
