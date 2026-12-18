import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import ArticleList from './ArticleList.vue';
import DraggableReorderList from 'dashboard/components-next/DraggableReorderList/DraggableReorderList.vue';

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(() => ({})),
  useStore: () => ({ dispatch: vi.fn() }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { portalSlug: 'demostracion' } }),
  useRouter: () => ({ push: vi.fn() }),
}));

describe('category article reordering', () => {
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
