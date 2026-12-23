import { mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import MessageContextMenu from './MessageContextMenu.vue';

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
  useTrack: vi.fn(),
}));
vi.mock('dashboard/routes/dashboard/settings/canned/AddCanned.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('./ReportCaptainMessageDialog.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('shared/composables/useMessageFormatter', () => ({
  useMessageFormatter: () => ({ getPlainText: value => value }),
}));

describe('create response from a message', () => {
  it('opens one form outside the conversation stacking context', async () => {
    const wrapper = mount(MessageContextMenu, {
      attachTo: document.body,
      props: {
        message: { id: 1, content: 'Mensaje propio' },
        enabledOptions: { cannedResponse: true },
      },
      global: {
        plugins: [createStore({ getters: { 'accounts/isRTL': () => false } })],
        mocks: { $t: key => key },
        stubs: {
          NextButton: true,
          ContextMenu: true,
          ReportCaptainMessageDialog: true,
          AddCannedModal: {
            props: ['responseContent'],
            template: '<div data-test="canned">{{ responseContent }}</div>',
          },
          'woot-modal': {
            template: '<div data-test="outer-modal"><slot /></div>',
          },
          'woot-delete-modal': true,
        },
      },
    });
    await wrapper.setData({ isCannedResponseModalOpen: true });
    const form = document.querySelector('[data-test=canned]');
    expect(form.textContent).toBe('Mensaje propio');
    expect(wrapper.element.contains(form)).toBe(false);
    expect(document.querySelector('[data-test=outer-modal]')).toBe(null);
    wrapper.unmount();
  });
});
