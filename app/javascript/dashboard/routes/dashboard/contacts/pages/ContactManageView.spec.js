import { shallowMount } from '@vue/test-utils';
import ContactManageView from './ContactManageView.vue';
import ContactsDetailsLayout from 'dashboard/components-next/Contacts/ContactsDetailsLayout.vue';

const { back, push, resolve } = vi.hoisted(() => ({
  back: vi.fn(),
  push: vi.fn(),
  resolve: vi.fn(),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({
    params: { accountId: '1', contactId: '9' },
    query: { page: '3', search: 'Ana' },
  }),
  useRouter: () => ({ back, push, resolve }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn().mockResolvedValue() }),
  useMapGetter: key => {
    if (key === 'contacts/getContactById') return { value: () => ({ id: 9 }) };
    if (key === 'contactNotes/getAllNotesByContactId')
      return { value: () => [] };
    return { value: {} };
  },
}));
vi.mock('dashboard/components-next/Contacts/ContactsDetailsLayout.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('dashboard/components-next/Contacts/Pages/ContactDetails.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock(
  'dashboard/components-next/Contacts/ContactsSidebar/ContactNotes.vue',
  () => ({ default: { template: '<div />' } })
);
vi.mock(
  'dashboard/components-next/Contacts/ContactsSidebar/ContactHistory.vue',
  () => ({ default: { template: '<div />' } })
);
vi.mock(
  'dashboard/components-next/Contacts/ContactsSidebar/ContactMedia.vue',
  () => ({ default: { template: '<div />' } })
);
vi.mock(
  'dashboard/components-next/Contacts/ContactsSidebar/ContactCustomAttributes.vue',
  () => ({ default: { template: '<div />' } })
);

describe('returning from a deleted contact', () => {
  it.each([
    ['contacts_dashboard_index', '1', true],
    ['contacts_dashboard_labels_index', '1', true],
    ['conversation_dashboard', '1', false],
    ['contacts_dashboard_index', '2', false],
  ])(
    'uses history only for a contact list in the same account: %s / %s',
    async (name, accountId, useHistory) => {
      window.history.replaceState({ back: '/previous' }, '', '/');
      resolve.mockReturnValue({ name, params: { accountId } });
      const wrapper = shallowMount(ContactManageView);
      await wrapper
        .findComponent(ContactsDetailsLayout)
        .vm.$emit('goToContactsList');
      if (useHistory) {
        expect(back).toHaveBeenCalledOnce();
        expect(push).not.toHaveBeenCalled();
      } else {
        expect(back).not.toHaveBeenCalled();
        expect(push).toHaveBeenCalledWith({
          name: 'contacts_dashboard_index',
          params: { accountId: '1' },
          query: { page: '3', search: 'Ana' },
        });
      }
      wrapper.unmount();
    }
  );
});
