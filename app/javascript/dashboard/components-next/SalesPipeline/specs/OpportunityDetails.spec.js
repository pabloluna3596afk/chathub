vi.mock('dashboard/components-next/UnsavedChangesGuard.vue', () => ({
  default: {
    template: '<div />',
    methods: { requestLeave: () => Promise.resolve(true) },
  },
}));
vi.mock('dashboard/composables/useCalendarTime', () => ({
  useCalendarTime: () => ({
    formatEventWhen: (value, locale) =>
      new Intl.DateTimeFormat(locale, {
        timeZone: 'America/Guayaquil',
        dateStyle: 'medium',
        timeStyle: 'short',
      }).format(new Date(value)),
  }),
}));
import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import { defineComponent, h } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import OpportunityDetails from '../OpportunityDetails.vue';
import en from 'dashboard/i18n/locale/en';

const opportunity = {
  id: 51,
  status: 'open',
  amount: '10.00',
  source: 'manual',
  contact: { id: 31, name: 'Ana Example' },
  stage: { id: 11, name: 'New', kind: 'open' },
  assignee: null,
  stageChanges: [],
};
const ButtonStub = defineComponent({
  props: {
    label: { type: String, default: '' },
    disabled: { type: Boolean, default: false },
  },
  emits: ['click'],
  setup(props, { emit }) {
    return () =>
      h(
        'button',
        { disabled: props.disabled, onClick: () => emit('click') },
        props.label
      );
  },
});
const InputStub = defineComponent({
  props: {
    label: { type: String, default: '' },
    messageType: { type: String, default: 'info' },
    modelValue: { type: [String, Number], default: '' },
  },
  emits: ['update:modelValue'],
  setup(props, { emit }) {
    return () =>
      h('input', {
        'aria-label': props.label,
        value: props.modelValue,
        'message-type': props.messageType,
        onInput: event => emit('update:modelValue', event.target.value),
      });
  },
});
const ComboBoxStub = defineComponent({
  props: {
    label: { type: String, default: '' },
    modelValue: { type: [String, Number], default: '' },
    options: { type: Array, default: () => [] },
  },
  emits: ['update:modelValue'],
  setup(props, { emit }) {
    return () =>
      h(
        'select',
        {
          'aria-label': props.label,
          value: props.modelValue,
          onChange: event =>
            emit(
              'update:modelValue',
              event.target.value === '' ? '' : Number(event.target.value)
            ),
        },
        [
          h('option', { value: '' }, ''),
          ...props.options.map(option =>
            h('option', { value: option.value }, option.label)
          ),
        ]
      );
  },
});

const render = (
  transition,
  update = vi.fn().mockResolvedValue(opportunity),
  fetchAssignable = vi.fn().mockResolvedValue(),
  role = 'agent'
) => {
  const store = createStore({
    modules: {
      opportunities: {
        namespaced: true,
        state: {
          selected: opportunity,
          uiFlags: { isMutating: false },
          stages: [opportunity.stage],
          lostReasons: [{ id: 7, name: 'Price' }],
        },
        getters: {
          getById: state => id =>
            state.selected?.id === id ? state.selected : null,
          getUIFlags: state => state.uiFlags,
          getStages: state => state.stages,
          getLostReasons: state => state.lostReasons,
        },
        actions: {
          transition,
          update: async (context, payload) => {
            const result = await update(context, payload);
            if (result) context.state.selected = result;
            return result;
          },
        },
      },
      agents: {
        namespaced: true,
        getters: { getAgents: () => [{ id: 1, name: 'Whole team' }] },
      },
      inboxAssignableAgents: {
        namespaced: true,
        getters: {
          getAssignableAgents: () => inboxId =>
            inboxId === 5 ? [{ id: 2, name: 'Inbox agent' }] : [],
        },
        actions: { fetch: fetchAssignable },
      },
    },
    getters: { getCurrentUser: () => ({ accounts: [{ id: 8, role }] }) },
  });
  const i18n = createI18n({ legacy: false, locale: 'en', messages: { en } });
  const wrapper = mount(OpportunityDetails, {
    props: { accountId: 8, opportunityId: 51 },
    global: {
      plugins: [store, i18n],
      stubs: {
        Dialog: defineComponent({
          props: {
            title: { type: String, default: '' },
            confirmButtonLabel: { type: String, default: '' },
            disableConfirmButton: { type: Boolean, default: false },
          },
          emits: ['confirm', 'close'],
          setup(props, { expose, emit, slots }) {
            expose({ open: () => {} });
            return () =>
              h('div', { role: 'dialog' }, [
                h('p', props.title),
                slots.default?.(),
                h(
                  'button',
                  {
                    disabled: props.disableConfirmButton,
                    onClick: () => emit('confirm'),
                  },
                  props.confirmButtonLabel
                ),
                h(
                  'button',
                  { onClick: () => emit('close') },
                  en.DIALOG.BUTTONS.CANCEL
                ),
              ]);
          },
        }),
        Button: ButtonStub,
        Input: InputStub,
        ComboBox: ComboBoxStub,
        StageBadge: true,
        RouterLink: true,
      },
    },
  });
  return { store, wrapper };
};

describe('OpportunityDetails confirmation flow', () => {
  it('opens the same delete confirmation for an authorized card action', async () => {
    const { wrapper } = render(vi.fn(), undefined, undefined, 'administrator');
    wrapper.vm.requestPendingAction('delete');
    await flushPromises();
    expect(wrapper.text()).toContain(en.SALES_PIPELINE.DELETE_CONFIRM);
  });

  it('does not offer a delete confirmation to an agent card action', async () => {
    const { wrapper } = render(vi.fn());
    wrapper.vm.requestPendingAction('delete');
    await flushPromises();
    expect(wrapper.text()).not.toContain(en.SALES_PIPELINE.DELETE_CONFIRM);
  });
  it('shows the saved loss note as text and the loss reason once', async () => {
    const { wrapper, store } = render(vi.fn());
    store.state.opportunities.selected = {
      ...opportunity,
      status: 'lost',
      closedAt: 1,
      lostReason: { name: 'Price' },
      lostNote: 'Customer postponed.\n<script>alert(1)</script>',
    };
    await wrapper.vm.$nextTick();

    expect(wrapper.text()).toContain(
      'Customer postponed.\n<script>alert(1)</script>'
    );
    expect(wrapper.text().match(/Price/g)).toHaveLength(1);
    expect(wrapper.find('script').exists()).toBe(false);
  });

  it('lets a dropped-to-won action be canceled without making a request', async () => {
    const transition = vi.fn();
    const { wrapper } = render(transition);
    const restoreFocus = vi.fn();
    wrapper.vm.requestPendingAction('win', restoreFocus);
    await wrapper.vm.$nextTick();

    expect(wrapper.text()).toContain(en.SALES_PIPELINE.CONFIRM.win);
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.DIALOG.BUTTONS.CANCEL)
      .trigger('click');
    await flushPromises();
    expect(transition).not.toHaveBeenCalled();
    expect(restoreFocus).toHaveBeenCalledOnce();
    expect(wrapper.text()).not.toContain(en.SALES_PIPELINE.CONFIRM.win);
  });

  it('waits for the updated table before restoring focus after confirming from a cell', async () => {
    const transition = vi
      .fn()
      .mockResolvedValue({ ...opportunity, status: 'won' });
    const restoreFocus = vi.fn();
    const { wrapper } = render(transition);
    wrapper.vm.requestPendingAction('win', restoreFocus);
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.CONFIRM_ACTION)
      .trigger('click');
    await flushPromises();
    expect(transition).toHaveBeenCalledWith(
      expect.anything(),
      expect.objectContaining({ waitForRefresh: true })
    );
    expect(restoreFocus).toHaveBeenCalledOnce();
  });

  it('confirms a dropped-to-won action through the existing transition action', async () => {
    const transition = vi
      .fn()
      .mockResolvedValue({ ...opportunity, status: 'won' });
    const { wrapper } = render(transition);
    wrapper.vm.requestPendingAction('win');
    await wrapper.vm.$nextTick();
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.CONFIRM_ACTION)
      .trigger('click');

    await vi.waitFor(() => expect(transition).toHaveBeenCalled());
    expect(transition).toHaveBeenCalledWith(
      expect.anything(),
      expect.objectContaining({
        accountId: 8,
        id: 51,
        action: 'win',
      })
    );
  });

  it('requires a loss reason before confirming a dropped-to-lost action', async () => {
    const transition = vi.fn().mockResolvedValue(opportunity);
    const { wrapper } = render(transition);
    wrapper.vm.requestPendingAction('lose');
    await wrapper.vm.$nextTick();

    const confirm = wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.CONFIRM_ACTION);
    expect(confirm.attributes('disabled')).toBeDefined();
    expect(transition).not.toHaveBeenCalled();
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Price')
      .trigger('click');
    expect(confirm.element.disabled).toBe(false);
    await confirm.trigger('click');
    await vi.waitFor(() => expect(transition).toHaveBeenCalled());
    expect(transition).toHaveBeenCalledWith(
      expect.anything(),
      expect.objectContaining({
        accountId: 8,
        id: 51,
        action: 'lose',
        payload: { lost_reason_id: 7, lost_note: null },
      })
    );
  });

  it('shows two decimals when marking won and keeps the exact value', async () => {
    const transition = vi.fn().mockResolvedValue(opportunity);
    const { wrapper, store } = render(transition);
    store.state.opportunities.selected = { ...opportunity, amount: '650.5' };
    await wrapper.vm.$nextTick();
    wrapper.vm.requestPendingAction('win');
    await wrapper.vm.$nextTick();
    expect(wrapper.get('[role="dialog"] input').element.value).toBe('650.50');
    await wrapper.get('[role="dialog"] button').trigger('click');
    expect(transition).toHaveBeenCalledWith(
      expect.anything(),
      expect.objectContaining({ action: 'win', payload: { amount: 650.5 } })
    );
  });

  it('does not close a sale with an unreadable amount', async () => {
    const transition = vi.fn();
    const { wrapper } = render(transition);
    wrapper.vm.requestPendingAction('win');
    await wrapper.vm.$nextTick();
    await wrapper.get('[role="dialog"] input').setValue('1.200,50');
    expect(
      wrapper.get('[role="dialog"] button').attributes('disabled')
    ).toBeDefined();
    const field = wrapper.get('[role="dialog"] input');
    expect(field.attributes('message-type')).toBe('error');
    await field.setValue('650.00');
    expect(field.attributes('message-type')).toBe('info');
    expect(transition).not.toHaveBeenCalled();
  });

  it('accepts an empty amount when marking won', async () => {
    const transition = vi.fn().mockResolvedValue(opportunity);
    const { wrapper } = render(transition);
    wrapper.vm.requestPendingAction('win');
    await wrapper.vm.$nextTick();
    await wrapper.get('[role="dialog"] input').setValue('');
    await wrapper.get('[role="dialog"] button').trigger('click');
    expect(transition).toHaveBeenCalledWith(
      expect.anything(),
      expect.objectContaining({ action: 'win', payload: { amount: null } })
    );
  });

  it('moves from the stepper using the existing manual transition', async () => {
    const transition = vi.fn().mockResolvedValue(opportunity);
    const { wrapper } = render(transition);
    await wrapper.get('[role="radio"]').trigger('click');
    expect(transition).toHaveBeenCalledWith(
      expect.anything(),
      expect.objectContaining({
        action: 'move',
        payload: { pipeline_stage_id: 11, reason: 'manual' },
      })
    );
  });

  it.each(['won', 'lost'])(
    'offers manual reopening for a closed %s sale without a time limit',
    async status => {
      const transition = vi.fn().mockResolvedValue(opportunity);
      const { wrapper, store } = render(transition);
      store.state.opportunities.selected = {
        ...opportunity,
        status,
        closedAt: 1,
        lostReason: status === 'lost' ? { name: 'Price' } : null,
      };
      await wrapper.vm.$nextTick();
      expect(wrapper.text()).toContain(status === 'won' ? 'Won on' : 'Lost on');
      await wrapper
        .findAll('button')
        .find(button => button.text() === en.SALES_PIPELINE.REOPEN)
        .trigger('click');
      await wrapper
        .findAll('button')
        .find(button => button.text() === en.SALES_PIPELINE.CONFIRM_ACTION)
        .trigger('click');
      expect(transition).toHaveBeenCalledWith(
        expect.anything(),
        expect.objectContaining({ action: 'reopen', payload: {} })
      );
    }
  );

  it('keeps the confirmation visible and reports server errors', async () => {
    const transition = vi
      .fn()
      .mockRejectedValue(new Error('close unavailable'));
    const { wrapper } = render(transition);
    wrapper.vm.requestPendingAction('win');
    await wrapper.vm.$nextTick();
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.CONFIRM_ACTION)
      .trigger('click');

    await vi.waitFor(() =>
      expect(wrapper.text()).toContain(en.SALES_PIPELINE.ACTION_ERROR)
    );
    expect(wrapper.text()).not.toContain('close unavailable');
    expect(wrapper.text()).toContain(en.SALES_PIPELINE.CONFIRM.win);
  });
});

describe('OpportunityDetails pending fields', () => {
  it('preserves a pending amount while accepting an owner saved from the table', async () => {
    const { wrapper, store } = render(vi.fn());
    await wrapper.get('[data-amount-display]').trigger('click');
    await wrapper.get('[data-amount-input]').setValue('195');
    await wrapper.get('[data-amount-input]').trigger('blur');
    store.state.opportunities.selected = {
      ...opportunity,
      assignee: { id: 1, name: 'Whole team' },
    };
    await flushPromises();
    expect(wrapper.get('[data-amount-display]').text()).toBe('$195.00');
    const ownerMenu = wrapper
      .findAllComponents(MenuPopover)
      .find(menu => menu.props('label') === en.SALES_PIPELINE.OWNER);
    expect(
      ownerMenu.props('menuItems').find(item => item.value === 1).isSelected
    ).toBe(true);
  });
  it('sends only the edited amount after confirmation', async () => {
    const update = vi
      .fn()
      .mockResolvedValue({ ...opportunity, amount: '195.00' });
    const { wrapper } = render(vi.fn(), update);
    expect(wrapper.get('[data-amount-display]').text()).toBe('$10.00');
    await wrapper.get('[data-amount-display]').trigger('click');
    const input = wrapper.get('[data-amount-input]');
    await input.setValue('195');
    await input.trigger('keydown', { key: 'Enter' });
    await input.trigger('blur');
    expect(update).not.toHaveBeenCalled();
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.SETTINGS.SAVE)
      .trigger('click');
    await flushPromises();
    expect(update).toHaveBeenCalledTimes(1);
    expect(update).toHaveBeenCalledWith(expect.anything(), {
      accountId: 8,
      id: 51,
      payload: { amount: 195 },
    });
    expect(wrapper.get('[role="status"]').text()).toBe('Saved');
  });
  it('sends only the edited owner while another person changes the amount', async () => {
    const update = vi
      .fn()
      .mockResolvedValue({ ...opportunity, amount: '88', assignee: { id: 1 } });
    const { wrapper, store } = render(vi.fn(), update);
    const menu = wrapper
      .findAllComponents(MenuPopover)
      .find(item => item.props('label') === en.SALES_PIPELINE.OWNER);
    menu.vm.$emit('action', { value: 1 });
    store.state.opportunities.selected = { ...opportunity, amount: '88' };
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.SETTINGS.SAVE)
      .trigger('click');
    await flushPromises();
    expect(update).toHaveBeenCalledWith(expect.anything(), {
      accountId: 8,
      id: 51,
      payload: { assignee_id: 1 },
    });
  });

  it('keeps the pending amount and explains a failed save', async () => {
    const update = vi.fn().mockRejectedValue({
      response: { data: { message: 'Amount cannot be changed' } },
    });
    const { wrapper } = render(vi.fn(), update);
    await wrapper.get('[data-amount-display]').trigger('click');
    await wrapper.get('[data-amount-input]').setValue('195');
    await wrapper.get('[data-amount-input]').trigger('blur');
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.SETTINGS.SAVE)
      .trigger('click');
    await flushPromises();
    expect(wrapper.get('[data-amount-display]').text()).toBe('$195.00');
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'Amount cannot be changed'
    );
  });
  it('cancels amount editing with Escape without saving', async () => {
    const update = vi.fn();
    const { wrapper } = render(vi.fn(), update);
    await wrapper.get('[data-amount-display]').trigger('click');
    await wrapper.get('[data-amount-input]').setValue('100');
    await wrapper
      .get('[data-amount-input]')
      .trigger('keydown', { key: 'Escape' });
    expect(update).not.toHaveBeenCalled();
    expect(wrapper.get('[data-amount-display]').text()).toBe('$10.00');
  });
  it('offers as owner only people with access to the inbox of the sale', async () => {
    const fetchAssignable = vi.fn().mockResolvedValue();
    const { wrapper, store } = render(vi.fn(), vi.fn(), fetchAssignable);
    const owners = () =>
      wrapper
        .findAllComponents(MenuPopover)
        .at(-1)
        .props('menuItems')
        .map(item => item.label);
    expect(owners()).toEqual([en.SALES_PIPELINE.UNASSIGNED, 'Whole team']);
    expect(fetchAssignable).not.toHaveBeenCalled();

    store.state.opportunities.selected = { ...opportunity, inboxId: 5 };
    await flushPromises();
    expect(fetchAssignable).toHaveBeenCalledWith(expect.anything(), [5]);
    expect(owners()).toEqual([en.SALES_PIPELINE.UNASSIGNED, 'Inbox agent']);
  });
  it.each([
    ['open_opportunity_restricted', en.SALES_PIPELINE.OPEN_RESTRICTED],
    ['assignee_without_inbox_access', en.SALES_PIPELINE.OWNER_WITHOUT_ACCESS],
  ])('explains %s in the user language', async (error, text) => {
    const update = vi.fn().mockRejectedValue({ response: { data: { error } } });
    const { wrapper } = render(vi.fn(), update);
    wrapper
      .findAllComponents(MenuPopover)
      .at(-1)
      .vm.$emit('action', { value: 9 });
    await flushPromises();
    expect(update).not.toHaveBeenCalled();
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.SETTINGS.SAVE)
      .trigger('click');
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toBe(text);
  });
  it('keeps the pending assignee on a failed save', async () => {
    const update = vi.fn().mockRejectedValue({
      response: { data: { message: 'Assignment unavailable' } },
    });
    const { wrapper } = render(vi.fn(), update);
    wrapper
      .findAllComponents(MenuPopover)
      .at(-1)
      .vm.$emit('action', { value: 9 });
    await flushPromises();
    expect(update).not.toHaveBeenCalled();
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.SETTINGS.SAVE)
      .trigger('click');
    await flushPromises();
    expect(update).toHaveBeenCalledWith(expect.anything(), {
      accountId: 8,
      id: 51,
      payload: { assignee_id: 9 },
    });
    expect(
      wrapper.findAllComponents(MenuPopover).at(-1).props('menuItems')[0]
        .isSelected
    ).toBe(false);
    expect(wrapper.get('[role="alert"]').text()).toBe('Assignment unavailable');
  });
});
