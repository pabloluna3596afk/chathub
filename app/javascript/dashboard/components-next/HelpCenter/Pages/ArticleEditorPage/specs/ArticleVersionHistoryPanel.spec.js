import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import ArticlesAPI from 'dashboard/api/helpCenter/articles';
import ArticleVersionHistoryPanel from '../ArticleVersionHistoryPanel.vue';

const openRestoreDialog = vi.fn();

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { portalSlug: 'help' } }),
}));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: ref('es') }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

vi.mock('dashboard/api/helpCenter/articles', () => ({
  default: { getVersions: vi.fn(), getVersion: vi.fn() },
}));

const stubs = {
  SidePanel: {
    setup(_, { expose }) {
      expose({ open: vi.fn(), close: vi.fn() });
    },
    template: '<div><slot /><slot name="footer" /></div>',
  },
  Avatar: true,
  Spinner: true,
  ArticleDiffContent: true,
  Dialog: {
    name: 'Dialog',
    setup(_, { expose }) {
      expose({ open: openRestoreDialog, close: vi.fn() });
    },
    template: '<div />',
  },
  Button: {
    props: ['label'],
    template: '<button class="panel-button">{{ label }}</button>',
  },
};

const article = {
  id: 1,
  status: 'published',
  title: 'Refund policy',
  content: '30 days',
};

const versions = [
  { id: 2, title: 'Refund policy', created_at: 1765267200, user: null },
  { id: 1, title: 'Refunds', created_at: 1765180800, user: null },
];

const deferred = () => {
  let resolve;
  const promise = new Promise(done => {
    resolve = done;
  });
  return { promise, resolve };
};

describe('ArticleVersionHistoryPanel', () => {
  beforeEach(() => {
    openRestoreDialog.mockClear();
    ArticlesAPI.getVersions.mockClear();
    ArticlesAPI.getVersions.mockResolvedValue({ data: { payload: versions } });
  });

  it('ignores a version that finishes loading after the panel is reopened', async () => {
    const slowVersion = deferred();
    const currentVersion = deferred();
    ArticlesAPI.getVersion
      .mockReturnValueOnce(slowVersion.promise)
      .mockReturnValueOnce(currentVersion.promise)
      .mockResolvedValue({
        data: { payload: { ...versions[1], content: '14 days' } },
      });
    const wrapper = mount(ArticleVersionHistoryPanel, {
      props: { article },
      global: { stubs },
    });

    wrapper.vm.open();
    await flushPromises();
    await wrapper.findAll('li button')[1].trigger('click');

    wrapper.vm.open();
    await flushPromises();
    expect(wrapper.findAll('li')).toHaveLength(2);
    await wrapper.findAll('li button')[0].trigger('click');
    await flushPromises();
    slowVersion.resolve({
      data: { payload: { ...versions[1], content: '14 days' } },
    });
    await flushPromises();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(true);
    expect(wrapper.text()).not.toContain(
      'HELP_CENTER.EDIT_ARTICLE_PAGE.VERSION_HISTORY.ALL_VERSIONS'
    );
    currentVersion.resolve({
      data: { payload: { ...versions[0], content: '30 days' } },
    });
    await flushPromises();
    expect(
      wrapper.findComponent({ name: 'ArticleDiffContent' }).props('toTitle')
    ).toBe('Refund policy');
  });

  it('shows what a version changed compared with the version before it', async () => {
    const versionContent = {
      2: { ...versions[0], content: '30 days' },
      1: { ...versions[1], content: '14 days' },
    };
    ArticlesAPI.getVersion.mockImplementation(({ versionId }) =>
      Promise.resolve({ data: { payload: versionContent[versionId] } })
    );
    const wrapper = mount(ArticleVersionHistoryPanel, {
      props: { article },
      global: { stubs },
    });

    wrapper.vm.open();
    await flushPromises();
    await wrapper.findAll('li button')[0].trigger('click');
    await flushPromises();

    expect(
      wrapper.findComponent({ name: 'ArticleDiffContent' }).props()
    ).toEqual({
      fromTitle: 'Refunds',
      fromContent: '14 days',
      toTitle: 'Refund policy',
      toContent: '30 days',
    });
  });

  it('shows the oldest version as entirely added', async () => {
    ArticlesAPI.getVersion.mockClear();
    ArticlesAPI.getVersion.mockResolvedValue({
      data: { payload: { ...versions[1], content: '14 days' } },
    });
    const wrapper = mount(ArticleVersionHistoryPanel, {
      props: { article },
      global: { stubs },
    });

    wrapper.vm.open();
    await flushPromises();
    await wrapper.findAll('li button')[1].trigger('click');
    await flushPromises();

    expect(ArticlesAPI.getVersion).toHaveBeenCalledTimes(1);
    expect(
      wrapper.findComponent({ name: 'ArticleDiffContent' }).props()
    ).toEqual({
      fromTitle: '',
      fromContent: '',
      toTitle: 'Refunds',
      toContent: '14 days',
    });
  });

  it('loads history for help-center accounts without adding a commercial gate', async () => {
    const wrapper = mount(ArticleVersionHistoryPanel, {
      props: { article },
      global: { stubs },
    });

    wrapper.vm.open();
    await flushPromises();

    expect(ArticlesAPI.getVersions).toHaveBeenCalled();
    expect(wrapper.findAll('li')).toHaveLength(2);
    expect(wrapper.find('h4').text()).toContain('diciembre');
    expect(wrapper.find('time').text()).not.toContain('ago');
  });

  it('requires confirmation before replacing unpublished changes', async () => {
    ArticlesAPI.getVersion.mockResolvedValue({
      data: { payload: { ...versions[1], content: '14 days' } },
    });
    const wrapper = mount(ArticleVersionHistoryPanel, {
      props: { article: { ...article, draftContent: 'Unpublished work' } },
      global: { stubs },
    });
    wrapper.vm.open();
    await flushPromises();
    await wrapper.findAll('li button')[1].trigger('click');
    await flushPromises();
    const restoreButton = wrapper
      .findAll('.panel-button')
      .find(button => button.text().endsWith('.RESTORE'));
    await restoreButton.trigger('click');

    expect(wrapper.emitted('restore')).toBeUndefined();
    const dialog = wrapper.findComponent({ name: 'Dialog' });
    expect(openRestoreDialog).toHaveBeenCalled();
    dialog.vm.$emit('confirm');
    expect(wrapper.emitted('restore')).toEqual([[1]]);
  });
});
