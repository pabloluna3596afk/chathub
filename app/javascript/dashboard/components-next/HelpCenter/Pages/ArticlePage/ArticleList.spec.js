import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import ArticleList from './ArticleList.vue';
import DraggableReorderList from 'dashboard/components-next/DraggableReorderList/DraggableReorderList.vue';
import ArticleCard from 'dashboard/components-next/HelpCenter/ArticleCard/ArticleCard.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const { dispatch, open, close } = vi.hoisted(() => ({
  dispatch: vi.fn(),
  open: vi.fn(),
  close: vi.fn(),
}));

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(() => ({})),
  useStore: () => ({ dispatch }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { portalSlug: 'demostracion' } }),
  useRouter: () => ({ push: vi.fn() }),
}));

describe('category article reordering', () => {
  it('only deletes an article after confirming its title', async () => {
    dispatch.mockResolvedValue({});
    const wrapper = shallowMount(ArticleList, {
      props: {
        articles: [{ id: 7, title: 'Reservar una cita', category: {} }],
      },
      global: {
        stubs: {
          DraggableReorderList: {
            props: ['items'],
            template:
              '<div><slot name="item" v-for="item in items" :item="item" /></div>',
          },
          Dialog: { methods: { open, close }, template: '<div />' },
        },
      },
    });
    wrapper
      .findComponent(ArticleCard)
      .vm.$emit('articleAction', { action: 'delete', id: 7 });
    await flushPromises();
    expect(open).toHaveBeenCalled();
    expect(dispatch).not.toHaveBeenCalledWith(
      'articles/delete',
      expect.anything()
    );
    expect(wrapper.findComponent(Dialog).attributes('title')).toBeTruthy();
    wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('articles/delete', {
      portalSlug: 'demostracion',
      articleId: 7,
    });
    wrapper.unmount();
  });

  it('finishes quietly when deleting the last article removes the list', async () => {
    const wrapper = shallowMount(ArticleList, {
      props: {
        articles: [{ id: 7, title: 'Reservar una cita', category: {} }],
      },
      global: {
        stubs: {
          DraggableReorderList: {
            props: ['items'],
            template:
              '<div><slot name="item" v-for="item in items" :item="item" /></div>',
          },
          Dialog: { methods: { open, close }, template: '<div />' },
        },
      },
    });
    dispatch.mockImplementation(async action => {
      if (action === 'articles/delete') wrapper.unmount();
    });
    wrapper
      .findComponent(ArticleCard)
      .vm.$emit('articleAction', { action: 'delete', id: 7 });
    await flushPromises();
    const confirm = wrapper.findComponent(Dialog).vm.$.vnode.props.onConfirm;
    await expect(confirm()).resolves.toBeUndefined();
  });

  it('passes pagination to the drag list even when the current page has just one article', async () => {
    const wrapper = shallowMount(ArticleList, {
      props: {
        articles: [{ id: 1 }],
        isCategoryArticles: true,
        currentPage: 2,
        totalPages: 3,
      },
    });
    const dragList = wrapper.findComponent(DraggableReorderList);

    expect(dragList.props()).toMatchObject({
      currentPage: 2,
      totalPages: 3,
      disabled: false,
    });
    dragList.vm.$emit('navigatePage', 3);
    expect(wrapper.emitted('navigatePage')).toEqual([[3]]);
    await wrapper.setProps({ selectedArticleIds: new Set([1]) });
    expect(dragList.props('disabled')).toBe(true);
    await wrapper.setProps({
      selectedArticleIds: new Set(),
      isSearching: true,
    });
    expect(dragList.props('disabled')).toBe(true);
    wrapper.unmount();
  });
});
