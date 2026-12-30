import { nextTick, reactive } from 'vue';
import { flushPromises } from '@vue/test-utils';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import { shallowMount } from '@vue/test-utils';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { computed } from 'vue';
import { AUTOMATIONS } from './constants';
import Input from 'dashboard/components-next/input/Input.vue';
import AutomationRuleForm from './AutomationRuleForm.vue';
import AutomationRunTypeSelector from './components/AutomationRunTypeSelector.vue';
import AutomationWaitCondition from './components/AutomationWaitCondition.vue';
const inboxes = vi.hoisted(() => ({ value: [] }));
const uiFlags = vi.hoisted(() => ({ value: {} }));
const salesFeature = vi.hoisted(() => ({ value: true }));
const pipelineState = vi.hoisted(() => ({
  activated: true,
  stages: [
    { id: 14, name: 'Quote', kind: 'open' },
    { id: 15, name: 'Won', kind: 'won' },
  ],
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({
    dispatch: vi.fn().mockResolvedValue(undefined),
  }),
  useMapGetter: key => {
    if (key === 'automations/getUIFlags') return uiFlags;
    if (key === 'opportunities/isActivated')
      return computed(() => pipelineState.activated);
    if (key === 'opportunities/getStages')
      return computed(() => pipelineState.stages);
    return inboxes;
  },
}));
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => ({ params: { accountId: '3' } }),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ isCloudFeatureEnabled: () => salesFeature.value }),
}));

vi.mock('dashboard/components-next/filter/operators', () => ({
  useOperators: () => ({ operators: { value: {} } }),
}));

const automationTypes = Object.fromEntries(
  [
    'conversation_created',
    'conversation_updated',
    'conversation_resolved',
    'message_created',
    'conversation_opened',
    'time_triggered',
  ].map(event => [
    event,
    {
      conditions: AUTOMATIONS[event].conditions.filter(
        condition => condition.key === 'opportunity_stage'
      ),
    },
  ])
);

const triggerStub = {
  template: '<div />',
  methods: {
    resetValidation: vi.fn(),
    validate: vi.fn(() => true),
  },
};

const waitConditionStub = {
  props: ['isSavedWait'],
  template: '<div />',
  methods: {
    resetValidation: vi.fn(),
    validate: vi.fn(() => true),
  },
};

const instantConditions = [
  {
    attribute_key: 'status',
    filter_operator: 'equal_to',
    values: 'open',
    query_operator: 'and',
    custom_attribute_type: '',
  },
];

const waitConditions = [
  {
    attribute_key: 'message_type',
    filter_operator: 'equal_to',
    values: 'outgoing',
    query_operator: 'and',
    custom_attribute_type: '',
  },
  {
    attribute_key: 'private_note',
    filter_operator: 'equal_to',
    values: false,
    query_operator: 'and',
    custom_attribute_type: '',
  },
  {
    attribute_key: 'priority',
    filter_operator: 'equal_to',
    values: 'high',
    query_operator: null,
    custom_attribute_type: '',
  },
];

const buildAutomation = ({ delayed = false } = {}) => ({
  name: 'Follow up',
  description: 'Follow up after a wait',
  event_name: delayed ? 'message_created' : 'conversation_created',
  execution_delay: delayed ? 60 : null,
  conditions: structuredClone(delayed ? waitConditions : instantConditions),
  actions: [{ action_name: 'assign_agent', action_params: [] }],
  files: [],
});

const panelOpen = vi.fn();
const panelClose = vi.fn();

const mountComponent = ({ mode, automation, withGuard = false }) =>
  shallowMount(AutomationRuleForm, {
    props: {
      mode,
      automation,
      automationTypes,
      getConditionDropdownValues: vi.fn(() => []),
      getActionDropdownValues: vi.fn(() => []),
      appendNewCondition: vi.fn(),
      appendNewAction: vi.fn(),
      removeFilter: vi.fn(),
      removeAction: vi.fn(),
      resetAction: vi.fn(),
      onEventChange: vi.fn(),
    },
    global: {
      stubs: {
        UnsavedChangesGuard: !withGuard,
        Dialog: {
          emits: ['confirm', 'close'],
          data: () => ({ shown: false }),
          methods: {
            open() {
              this.shown = true;
            },
            close() {
              this.shown = false;
            },
          },
          template: `<div v-if="shown"><button data-test="keep" @click="$emit('close')" /><button data-test="discard" @click="$emit('confirm')" /></div>`,
        },
        SidePanel: {
          props: ['beforeClose'],
          template: '<div><slot /><slot name="footer" /></div>',
          methods: {
            open: panelOpen,
            close: panelClose,
          },
        },
        AutomationInstantTrigger: triggerStub,
        AutomationWaitCondition: waitConditionStub,
        AutomationActions: {
          props: ['modelValue'],
          template:
            '<div><slot v-for="action in modelValue" name="captain-summary" :action="action" /></div>',
        },
        NextButton: {
          emits: ['click'],
          props: ['disabled', 'isLoading'],
          template:
            '<button :disabled="disabled" @click="$emit(\'click\')"><slot /></button>',
        },
      },
    },
  });

const selectRunType = async (wrapper, isDelayed) => {
  wrapper
    .findComponent(AutomationRunTypeSelector)
    .vm.$emit('update:modelValue', isDelayed);
  await nextTick();
};

describe('AutomationRuleForm', () => {
  it('disables submit and shows loading while the API saves', async () => {
    uiFlags.value = { isCreating: true };
    const wrapper = mountComponent({
      mode: 'create',
      automation: buildAutomation(),
    });
    const submit = wrapper.find('button:last-child');
    expect(submit.attributes('disabled')).toBeDefined();
    await submit.trigger('click');
    expect(wrapper.emitted('save')).toBeUndefined();
  });

  it('shows inline field errors and scrolls to the first one', async () => {
    const scroll = vi.fn();
    Element.prototype.scrollIntoView = scroll;
    const automation = buildAutomation();
    automation.name = '';
    automation.description = '';
    const wrapper = mountComponent({ mode: 'create', automation });
    await wrapper.find('button:last-child').trigger('click');
    await nextTick();
    expect(wrapper.findAllComponents(Input)[0].props('message')).toBe(
      'AUTOMATION.ADD.FORM.NAME.ERROR'
    );
    expect(wrapper.findAllComponents(Input)[1].props('message')).toBe(
      'AUTOMATION.ADD.FORM.DESC.ERROR'
    );
    expect(scroll).toHaveBeenCalledWith({
      block: 'center',
      behavior: 'smooth',
    });
    wrapper.unmount();
  });

  it('scrolls to server lint findings', async () => {
    const scroll = vi.fn();
    Element.prototype.scrollIntoView = scroll;
    const wrapper = mountComponent({
      mode: 'create',
      automation: buildAutomation(),
    });
    wrapper.vm.setLintFindings({ errors: [{ code: 'empty_actions' }] });
    await nextTick();
    expect(wrapper.get('[role="alert"]').text()).toContain('empty_actions');
    expect(scroll).toHaveBeenCalled();
    wrapper.unmount();
  });

  beforeEach(() => {
    vi.clearAllMocks();
    inboxes.value = [];
    uiFlags.value = {};
    salesFeature.value = true;
    pipelineState.activated = true;
    pipelineState.stages = [
      { id: 14, name: 'Quote', kind: 'open' },
      { id: 15, name: 'Won', kind: 'won' },
    ];
  });

  it('provides only open stage IDs and preserves saved E5 controls when the feature is disabled', async () => {
    const automation = buildAutomation();
    automation.event_name = 'time_triggered';
    automation.conditions = [
      {
        attribute_key: 'opportunity_stage',
        filter_operator: 'equal_to',
        values: [14],
        query_operator: null,
      },
    ];
    automation.actions = [
      { action_name: 'move_opportunity_stage', action_params: [14] },
      { action_name: 'create_opportunity', action_params: [] },
    ];
    salesFeature.value = false;
    const wrapper = mountComponent({ mode: 'edit', automation });
    await nextTick();

    const attributes = wrapper.vm.$.setupState.filterTypes;
    const stageFilter = attributes.find(
      filter => filter.attributeKey === 'opportunity_stage'
    );
    expect(stageFilter.options).toEqual([{ id: 14, name: 'Quote' }]);
    const actionTypes = wrapper.vm.$.setupState.automationActionTypes;
    expect(actionTypes.map(action => action.key)).toContain(
      'move_opportunity_stage'
    );
    expect(actionTypes.map(action => action.key)).toContain(
      'create_opportunity'
    );
    wrapper.unmount();

    const newRule = buildAutomation();
    newRule.event_name = 'time_triggered';
    newRule.conditions = [];
    newRule.actions = [{ action_name: 'send_message', action_params: [] }];
    const createWrapper = mountComponent({
      mode: 'create',
      automation: newRule,
    });
    expect(
      createWrapper.vm.$.setupState.automationActionTypes.map(
        action => action.key
      )
    ).not.toContain('create_opportunity');
    createWrapper.unmount();
  });

  it('summarizes who is assigned per inbox and flags unconnected ones without blocking editing', async () => {
    inboxes.value = [
      {
        id: 1,
        name: 'Sales',
        captain_assistant: { id: 7, name: 'Sales assistant' },
      },
      { id: 2, name: 'Support', captain_assistant: null },
    ];
    const automation = buildAutomation();
    automation.conditions = [
      {
        attribute_key: 'inbox_id',
        filter_operator: 'equal_to',
        values: [{ id: 1 }, { id: 2 }],
      },
    ];
    automation.actions = [
      { action_name: 'assign_agent', action_params: [{ id: 'captain:7' }] },
    ];
    const wrapper = mountComponent({ mode: 'edit', automation });
    const summary = wrapper.get('[data-testid="captain-summary"]').text();
    expect(summary).toContain('CAPTAIN.ASSIGNMENT.SUMMARY.OK');
    expect(summary).toContain('CAPTAIN.ASSIGNMENT.SUMMARY.NONE');
    await wrapper.vm.open();
    expect(panelOpen).toHaveBeenCalled();
    wrapper.unmount();
  });

  it('opens a rule whose conditions hold reactive dropdown options', async () => {
    const automation = buildAutomation();
    // Conditions hydrated from store-backed dropdowns (inboxes, agents, contacts) hold
    // reactive option objects rather than plain ones.
    automation.conditions[0].values = [reactive({ id: 1, name: 'Sales' })];
    const wrapper = mountComponent({ mode: 'edit', automation });

    await wrapper.vm.open();
    await nextTick();

    expect(panelOpen).toHaveBeenCalled();
  });

  it('restores unsaved wait conditions after switching a new rule to instant and back', async () => {
    const automation = buildAutomation();
    const wrapper = mountComponent({ mode: 'create', automation });
    await wrapper.vm.open();
    await nextTick();

    await selectRunType(wrapper, true);
    automation.event_name = 'message_created';
    automation.conditions = structuredClone(waitConditions);

    await selectRunType(wrapper, false);
    expect(automation.event_name).toBe('conversation_created');
    expect(automation.conditions).toEqual(instantConditions);

    await selectRunType(wrapper, true);
    expect(automation.event_name).toBe('message_created');
    expect(automation.conditions).toEqual(waitConditions);
    expect(
      wrapper.findComponent(AutomationWaitCondition).props('isSavedWait')
    ).toBe(true);
  });

  it('restores saved wait conditions after editing the instant draft', async () => {
    const automation = buildAutomation({ delayed: true });
    const wrapper = mountComponent({ mode: 'edit', automation });
    await wrapper.vm.open(60);
    await nextTick();

    await selectRunType(wrapper, false);
    automation.event_name = 'conversation_created';
    automation.conditions = structuredClone(instantConditions);

    await selectRunType(wrapper, true);
    expect(automation.event_name).toBe('message_created');
    expect(automation.conditions).toEqual(waitConditions);
    expect(
      wrapper.findComponent(AutomationWaitCondition).props('isSavedWait')
    ).toBe(true);
  });
});

it('treats clearing an initially empty new automation as unchanged', async () => {
  const automation = reactive(buildAutomation());
  automation.name = null;
  automation.description = null;
  const wrapper = mountComponent({
    mode: 'create',
    automation,
    withGuard: true,
  });
  await wrapper.vm.open();
  automation.name = 'Temporary';
  automation.description = 'Temporary';
  await nextTick();
  automation.name = '';
  automation.description = '';
  await nextTick();
  expect(
    wrapper.getComponent(UnsavedChangesGuard).props('hasUnsavedChanges')
  ).toBe(false);
  wrapper.unmount();
});

describe.each(['create', 'edit'])('unsaved automation: %s', mode => {
  it('starts clean, detects nested changes and stops warning when they are undone or saved', async () => {
    const automation = reactive(buildAutomation());
    const wrapper = mountComponent({ mode, automation, withGuard: true });
    await wrapper.vm.open();
    const guard = wrapper.getComponent(UnsavedChangesGuard);
    expect(guard.props('hasUnsavedChanges')).toBe(false);
    automation.name = 'Draft name';
    automation.conditions[0].values = 'pending';
    automation.actions[0].action_params = [{ id: 12 }];
    await nextTick();
    expect(guard.props('hasUnsavedChanges')).toBe(true);
    automation.name = 'Follow up';
    automation.conditions[0].values = 'open';
    automation.actions[0].action_params = [];
    await nextTick();
    expect(guard.props('hasUnsavedChanges')).toBe(false);
    automation.description = 'Saved description';
    await nextTick();
    wrapper.vm.close();
    await nextTick();
    expect(guard.props('hasUnsavedChanges')).toBe(false);
    wrapper.unmount();
  });

  it('asks before closing and preserves a rejected save for editing', async () => {
    const automation = reactive(buildAutomation());
    const wrapper = mountComponent({ mode, automation, withGuard: true });
    await wrapper.vm.open();
    automation.name = 'Retry automation';
    automation.actions = [
      { action_name: 'send_message', action_params: ['Hello'] },
    ];
    await nextTick();
    await wrapper.find('button:last-child').trigger('click');
    expect(wrapper.emitted('save')).toHaveLength(1);
    wrapper.vm.setLintFindings({ errors: [{ code: 'invalid_condition' }] });
    const requestLeave = wrapper.getComponent(SidePanel).props('beforeClose');
    const cancelled = requestLeave();
    await flushPromises();
    await wrapper.get('[data-test="keep"]').trigger('click');
    expect(await cancelled).toBe(false);
    expect(automation.name).toBe('Retry automation');
    expect(
      wrapper.getComponent(UnsavedChangesGuard).props('hasUnsavedChanges')
    ).toBe(true);
    const discard = requestLeave();
    await flushPromises();
    await wrapper.get('[data-test="discard"]').trigger('click');
    expect(await discard).toBe(true);
    wrapper.unmount();
  });
});
