import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import LabelBox from '../LabelBox.vue';
import LabelDropdown from 'shared/components/ui/label/LabelDropdown.vue';
import AddLabelModal from 'dashboard/routes/dashboard/settings/labels/AddLabel.vue';
import Label from 'dashboard/components/ui/Label.vue';
import LabelSuggestionChip from 'dashboard/components-next/Conversation/LabelSuggestionChip.vue';
const push = vi.hoisted(() => vi.fn());
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));
vi.mock('dashboard/composables/useKeyboardEvents', () => ({
  useKeyboardEvents: vi.fn(),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: { value: { settings: { label_suggestion_mode: 'all' } } },
  }),
}));

describe('conversation labels', () => {
  it('edits contact labels separately, follows live updates and never shows a conversation suggestion there', async () => {
    const applyContact = vi.fn();
    const applyConversation = vi.fn();
    const store = createStore({
      state: { contactLabels: ['vip'] },
      getters: {
        getCurrentAccountId: () => 1,
        getCurrentRole: () => 'agent',
        getSelectedChat: () => ({ id: 9, label_suggestion: { label_id: 2 } }),
        'labels/getLabels': () => [
          { id: 1, title: 'vip', color: '#336699' },
          { id: 2, title: 'appointment', color: '#336699' },
        ],
        'contactLabels/getUIFlags': () => ({}),
        'contactLabels/getContactLabels': state => () => state.contactLabels,
        'conversationLabels/getUIFlags': () => ({}),
        'conversationLabels/getConversationLabels': () => () => ['appointment'],
      },
      mutations: {
        liveContactLabels: (state, labels) => {
          state.contactLabels = labels;
        },
      },
      actions: {
        'contactLabels/get': vi.fn(),
        'contactLabels/update': (_, payload) => applyContact(payload),
        'conversationLabels/update': (_, payload) => applyConversation(payload),
      },
    });
    const wrapper = mount(LabelBox, {
      props: { contactId: 42 },
      global: {
        plugins: [store],
        components: { 'woot-label': Label },
        directives: { 'on-clickaway': {}, tooltip: {} },
        stubs: { 'fluent-icon': true },
      },
    });
    expect(wrapper.findComponent(LabelSuggestionChip).exists()).toBe(false);
    expect(wrapper.getComponent(Label).props('title')).toBe('vip');
    await wrapper.findComponent({ name: 'AddLabel' }).vm.$emit('add');
    await flushPromises();
    await wrapper
      .getComponent(LabelDropdown)
      .vm.$emit('add', { title: 'appointment' });
    expect(applyContact).toHaveBeenCalledWith({
      contactId: 42,
      labels: ['vip', 'appointment'],
    });
    expect(applyConversation).not.toHaveBeenCalled();
    store.commit('liveContactLabels', ['appointment']);
    await flushPromises();
    expect(
      wrapper.findAllComponents(Label).map(label => label.props('title'))
    ).toEqual(['appointment']);
    await wrapper.getComponent(Label).vm.$emit('remove', 'appointment');
    expect(applyContact).toHaveBeenLastCalledWith({
      contactId: 42,
      labels: [],
    });
    wrapper.unmount();
  });

  it('creates outside the dropdown, prefills and applies the created label, and navigates only from its name', async () => {
    const apply = vi.fn();
    const created = { id: 2, title: 'seguimiento', color: '#336699' };
    const store = createStore({
      state: { labels: [{ id: 1, title: 'vip', color: '#336699' }] },
      getters: {
        getCurrentAccountId: () => 1,
        getCurrentRole: () => 'administrator',
        getSelectedChat: () => ({ id: 9 }),
        'labels/getLabels': state => state.labels,
        'labels/getUIFlags': () => ({}),
        'conversationLabels/getUIFlags': () => ({}),
        'conversationLabels/getConversationLabels': () => () => ['vip'],
      },
      actions: {
        'labels/create': ({ state }) => {
          state.labels.push(created);
          return created;
        },
        'conversationLabels/update': (_, payload) => apply(payload),
      },
    });
    const wrapper = mount(LabelBox, {
      attachTo: document.body,
      global: {
        plugins: [store],
        components: { 'woot-label': Label },
        directives: {
          'on-clickaway': {
            mounted: el => {
              el.dataset.clickaway = 'true';
            },
          },
        },
        stubs: {
          'woot-modal': {
            props: ['show'],
            template: '<div data-testid="label-modal"><slot /></div>',
          },
          'woot-modal-header': true,
          'woot-input': true,
          'woot-color-picker': true,
          'woot-dropdown-menu': { template: '<div><slot /></div>' },
          'fluent-icon': true,
        },
      },
    });
    await wrapper.findComponent({ name: 'AddLabel' }).vm.$emit('add');
    await flushPromises();
    const dropdown = wrapper.getComponent(LabelDropdown);
    await dropdown.get('input').setValue('seguimiento');
    // The search field adds its own clear button first.
    await dropdown.findAll('button').at(-1).trigger('click');
    await flushPromises();
    expect(wrapper.findComponent(LabelDropdown).exists()).toBe(false);
    const modal = wrapper.getComponent(AddLabelModal);
    expect(modal.vm.title).toBe('seguimiento');
    expect(
      document
        .querySelector('[data-clickaway]')
        .contains(document.querySelector('[data-testid="label-modal"]'))
    ).toBe(false);
    await modal.vm.addLabel();
    await flushPromises();
    expect(apply).toHaveBeenCalledWith({
      conversationId: 9,
      labels: ['vip', 'seguimiento'],
    });
    expect(document.querySelector('[data-testid="label-modal"]')).toBeNull();
    const chip = wrapper.getComponent(Label);
    await chip.get('button[type="button"]').trigger('click');
    expect(push).toHaveBeenLastCalledWith({
      name: 'label_conversations',
      params: { accountId: 1, label: 'vip' },
    });
    push.mockClear();
    await chip.get('.label-close--button').trigger('click');
    expect(push).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('shows the suggested label in the same row as the labels', () => {
    const store = createStore({
      getters: {
        getCurrentAccountId: () => 1,
        getCurrentRole: () => 'agent',
        getSelectedChat: () => ({
          id: 9,
          status: 'open',
          labels: [],
          label_suggestion: { label_id: 1 },
        }),
        'labels/getLabels': () => [{ id: 1, title: 'vip', color: '#336699' }],
        'conversationLabels/getUIFlags': () => ({}),
        'conversationLabels/getConversationLabels': () => () => [],
      },
    });
    const wrapper = mount(LabelBox, {
      global: {
        plugins: [store],
        components: { 'woot-label': Label },
        directives: { 'on-clickaway': {}, tooltip: {} },
        stubs: { 'fluent-icon': true },
      },
    });
    const chip = wrapper.getComponent(LabelSuggestionChip);
    expect(chip.props('size')).toBe('details');
    const add = wrapper.findComponent({ name: 'AddLabel' });
    expect(
      chip.get('[data-testid="label-suggestion-chip"]').element.parentElement
    ).toBe(add.element.parentElement);
  });
});
