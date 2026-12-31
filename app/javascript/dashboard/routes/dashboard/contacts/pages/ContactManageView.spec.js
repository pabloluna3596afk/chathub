import { shallowMount } from '@vue/test-utils';
import ContactManageView from './ContactManageView.vue';
import ContactsDetailsLayout from 'dashboard/components-next/Contacts/ContactsDetailsLayout.vue';

const { back, push, resolve, flags, permissions } = vi.hoisted(() => ({
  back: vi.fn(),
  push: vi.fn(),
  resolve: vi.fn(),
  flags: new Set(),
  permissions: { allowed: true },
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({
    params: { accountId: '1', contactId: '9' },
    query: { page: '3', search: 'Ana' },
  }),
  useRouter: () => ({ back, push, resolve }),
}));
vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({
    isFeatureFlagEnabled: key => flags.has(key),
    checkPermissions: () => permissions.allowed,
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn().mockResolvedValue() }),
  useMapGetter: key => {
    if (key === 'contacts/getContactById') return { value: () => ({ id: 9 }) };
    if (key === 'contactConversations/getAllConversationsByContactId')
      return { value: () => [] };
    if (key === 'contactNotes/getAllNotesByContactId')
      return { value: () => [] };
    return { value: {} };
  },
}));
vi.mock('dashboard/components-next/Contacts/ContactsDetailsLayout.vue', () => ({
  default: { template: '<div><slot /></div>' },
}));
vi.mock('dashboard/components-next/Contacts/Pages/ContactDetails.vue', () => ({
  default: { name: 'ContactDetails', template: '<div />' },
}));
vi.mock(
  'dashboard/components-next/Contacts/ContactsSidebar/ContactNotes.vue',
  () => ({ default: { name: 'ContactNotes', template: '<div />' } })
);
vi.mock(
  'dashboard/components-next/Contacts/ContactsSidebar/ContactHistory.vue',
  () => ({ default: { name: 'ContactHistory', template: '<div />' } })
);
vi.mock(
  'dashboard/components-next/Contacts/ContactsSidebar/ContactMedia.vue',
  () => ({ default: { name: 'ContactMedia', template: '<div />' } })
);
vi.mock(
  'dashboard/components-next/Contacts/ContactsSidebar/ContactCustomAttributes.vue',
  () => ({ default: { template: '<div />' } })
);

vi.mock(
  'dashboard/components-next/InternalTasks/ConversationTasksPanel.vue',
  () => ({ default: { name: 'ConversationTasksPanel', template: '<div />' } })
);
vi.mock(
  'dashboard/components/widgets/conversation/CalendarEventsList.vue',
  () => ({ default: { name: 'CalendarEventsList', template: '<div />' } })
);
vi.mock(
  'dashboard/components-next/SalesPipeline/ConversationOpportunityPanel.vue',
  () => ({
    default: { name: 'ConversationOpportunityPanel', template: '<div />' },
  })
);
vi.mock(
  'dashboard/components-next/Contacts/ContactConversationMetrics.vue',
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

describe('contact feature conditions', () => {
  const panels = [
    'ConversationOpportunityPanel',
    'ConversationTasksPanel',
    'CalendarEventsList',
  ];
  const features = ['sales_pipeline', 'internal_tasks', 'calendar_integration'];
  beforeEach(() => {
    flags.clear();
    permissions.allowed = true;
  });
  afterEach(() => {
    flags.clear();
    permissions.allowed = true;
  });
  it.each([0, 1, 2])('mounts only the enabled module %s', index => {
    flags.add(features[index]);
    const wrapper = shallowMount(ContactManageView, {
      global: { renderStubDefaultSlot: true },
    });
    panels.forEach((name, i) =>
      expect(wrapper.findComponent({ name }).exists()).toBe(i === index)
    );
    wrapper.unmount();
  });
  it('keeps the complete core profile with every optional module disabled', () => {
    const wrapper = shallowMount(ContactManageView, {
      global: { renderStubDefaultSlot: true },
    });
    expect(wrapper.findComponent({ name: 'ContactDetails' }).exists()).toBe(
      true
    );
    expect(wrapper.findComponent({ name: 'ContactHistory' }).exists()).toBe(
      true
    );
    expect(wrapper.findComponent({ name: 'ContactNotes' }).exists()).toBe(true);
    expect(wrapper.findComponent({ name: 'ContactMedia' }).exists()).toBe(true);
    panels.forEach(name =>
      expect(wrapper.findComponent({ name }).exists()).toBe(false)
    );
    wrapper.unmount();
  });
  it('does not mount enabled modules without the matching permission', () => {
    features.forEach(key => flags.add(key));
    permissions.allowed = false;
    const wrapper = shallowMount(ContactManageView, {
      global: { renderStubDefaultSlot: true },
    });
    panels.forEach(name =>
      expect(wrapper.findComponent({ name }).exists()).toBe(false)
    );
    wrapper.unmount();
  });
});
