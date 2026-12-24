import { flushPromises, mount } from '@vue/test-utils';
import ContactsDetailsLayout from './ContactsDetailsLayout.vue';

const { dispatch } = vi.hoisted(() => ({ dispatch: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock(
  'dashboard/components-next/NewConversation/ComposeConversation.vue',
  () => ({ default: { template: '<div />' } })
);
vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({ checkPermissions: () => true }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { contactId: 9 } }),
}));

describe('contact detail deletion lifecycle', () => {
  it('returns to the list even when deleting removes the selected contact before the request resolves', async () => {
    const wrapper = mount(ContactsDetailsLayout, {
      props: { selectedContact: { id: 9, name: 'Revisión' } },
      global: {
        mocks: { $t: key => key },
        stubs: {
          Button: true,
          Breadcrumb: true,
          VoiceCallButton: true,
          ComposeConversation: true,
          ContactMergeDialog: true,
          MenuPopover: {
            emits: ['action'],
            template:
              '<div><slot name="trigger" /><button data-test="delete" @click="$emit(\'action\', { action: \'delete\' })">Delete</button></div>',
          },
          Dialog: {
            data: () => ({ visible: false }),
            methods: {
              open() {
                this.visible = true;
              },
              close() {
                this.visible = false;
              },
            },
            template:
              '<button v-if="visible" data-test="confirm" @click="$emit(\'confirm\')">Confirm</button>',
          },
        },
      },
    });
    dispatch.mockImplementation(async () => {
      await wrapper.setProps({ selectedContact: {} });
    });
    await wrapper.get('[data-test=delete]').trigger('click');
    await wrapper.get('[data-test=confirm]').trigger('click');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('contacts/delete', 9);
    expect(wrapper.emitted('goToContactsList')).toHaveLength(1);
    wrapper.unmount();
  });
});
