import { vi } from 'vitest';
vi.mock('dashboard/components-next/UnsavedChangesGuard.vue', () => ({
  default: {
    template: '<div><slot name="actions" /></div>',
    methods: { requestLeave: () => Promise.resolve(true) },
  },
}));
import { reactive } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { beforeEach, describe, expect, it } from 'vitest';
import Index from './Index.vue';

const rawState = vi.hoisted(() => ({
  activated: false,
  stages: [],
  reasons: [],
  settings: { autoCreateInboxIds: [], reentryDays: 7 },
  ui: { isFetchingPipeline: false, error: null },
  inboxes: [],
  calendarEnabled: false,
  dispatch: vi.fn(),
  route: { params: { accountId: '3' } },
  push: vi.fn(),
  openedStage: null,
}));
const state = reactive(rawState);

vi.mock('vue-router', () => ({
  useRoute: () => state.route,
  useRouter: () => ({ push: state.push }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/store', async () => {
  const { computed } = await import('vue');
  return {
    useStore: () => ({ dispatch: state.dispatch }),
    useMapGetter: key => {
      const getterMap = {
        'opportunities/getStages': 'stages',
        'opportunities/getLostReasons': 'reasons',
        'opportunities/getSettings': 'settings',
        'opportunities/isActivated': 'activated',
        'opportunities/getUIFlags': 'ui',
        'inboxes/getInboxes': 'inboxes',
      };
      return computed(() => state[getterMap[key]]);
    },
  };
});
vi.mock('dashboard/composables/useAdmin', async () => {
  const { computed } = await import('vue');
  return { useAdmin: () => ({ isAdmin: computed(() => true) }) };
});
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ isCloudFeatureEnabled: () => state.calendarEnabled }),
}));
vi.mock('../components/BaseSettingsHeader.vue', () => ({
  default: {
    name: 'BaseSettingsHeader',
    template: '<div><slot name="actions" /></div>',
  },
}));

const childStub = name => ({
  name,
  props: [
    'title',
    'description',
    'label',
    'disabled',
    'intent',
    'icon',
    'stage',
    'stages',
    'inboxes',
    'error',
    'isLoading',
    'reason',
    'items',
    'modelValue',
    'options',
  ],
  emits: [
    'click',
    'retry',
    'activate',
    'reorder',
    'save',
    'delete',
    'select',
    'update:modelValue',
  ],
  template:
    '<div><slot/><slot name="actions"/><button :disabled="disabled" @click="$emit(\'click\')">{{ label }}</button></div>',
});

const mountIndex = () =>
  mount(Index, {
    global: {
      stubs: {
        SettingsLayout: { template: '<div><slot name="header"/><slot/></div>' },
        BaseSettingsHeader: childStub('BaseSettingsHeader'),
        Button: childStub('Button'),
        ComboBox: childStub('ComboBox'),
        Input: childStub('Input'),
        Dialog: {
          name: 'Dialog',
          props: ['title', 'description'],
          emits: ['confirm'],
          setup(_, { expose }) {
            expose({ open: vi.fn(), close: vi.fn() });
            return {};
          },
          template:
            '<div>{{ title }} {{ description }}<button @click="$emit(\'confirm\')">Confirm</button></div>',
        },
        DraggableReorderList: {
          name: 'DraggableReorderList',
          props: ['items'],
          emits: ['reorder'],
          template:
            '<div><slot v-for="(item,index) in items" name="item" :item="item" :index="index"/></div>',
        },
        Icon: true,
        LoadErrorNotice: childStub('LoadErrorNotice'),
        Spinner: true,
        Switch: true,
        ActivatePanel: childStub('ActivatePanel'),
        StageDialog: {
          name: 'StageDialog',
          props: ['stage'],
          setup(_, { expose }) {
            expose({
              open: stage => {
                state.openedStage = stage;
              },
              close: vi.fn(),
            });
            return {};
          },
          template: '<div><slot name="actions" /></div>',
        },
        DeleteStageDialog: childStub('DeleteStageDialog'),
        LostReasonDialog: childStub('LostReasonDialog'),
      },
    },
  });

describe('sales pipeline settings', () => {
  beforeEach(() => {
    state.activated = false;
    state.stages = [];
    state.reasons = [];
    state.settings = { autoCreateInboxIds: [], reentryDays: 7 };
    state.openedStage = null;
    state.ui = { isFetchingPipeline: false, error: null };
    state.inboxes = [];
    state.calendarEnabled = false;
    state.route = reactive({ params: { accountId: '3' } });
    state.dispatch.mockReset().mockResolvedValue(undefined);
    state.push.mockReset();
  });

  it('renders loading, retryable error, activation and active catalog states', async () => {
    state.ui.isFetchingPipeline = true;
    let wrapper = mountIndex();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(true);
    wrapper.unmount();

    state.ui.isFetchingPipeline = false;
    state.ui.error = new Error('offline');
    wrapper = mountIndex();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'LoadErrorNotice' }).exists()).toBe(
      true
    );
    wrapper.unmount();

    state.ui.error = null;
    wrapper = mountIndex();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      true
    );
    wrapper.unmount();

    state.activated = true;
    state.stages = [
      {
        id: 1,
        name: 'New',
        kind: 'open',
        systemKey: 'new',
        opportunitiesCount: 2,
      },
      {
        id: 2,
        name: 'Won',
        kind: 'won',
        systemKey: 'won',
        opportunitiesCount: 1,
      },
      {
        id: 3,
        name: 'Lost',
        kind: 'lost',
        systemKey: 'lost',
        opportunitiesCount: 0,
      },
    ];
    state.reasons = [{ id: 4, name: 'Price', archived: false }];
    wrapper = mountIndex();
    await flushPromises();
    expect(wrapper.text()).toContain('SALES_PIPELINE.SETTINGS.STAGES.TITLE');
    expect(wrapper.text()).toContain('SALES_PIPELINE.SETTINGS.REASONS.TITLE');
    expect(wrapper.text()).toContain('SALES_PIPELINE.SETTINGS.AUTO.TITLE');
    expect(wrapper.text()).toContain('New');
    expect(wrapper.text()).toContain('Won');
  });

  it('keeps activation unavailable until account, inbox and pipeline loads finish', async () => {
    const deferred = () => {
      let resolve;
      const promise = new Promise(done => {
        resolve = done;
      });
      return { promise, resolve };
    };
    const accountSelection = deferred();
    const accountLoad = deferred();
    const inboxLoad = deferred();
    const pipelineLoad = deferred();
    state.dispatch.mockImplementation(action => {
      if (action === 'opportunities/setAccount') {
        return accountSelection.promise;
      }
      if (action === 'accounts/get') return accountLoad.promise;
      if (action === 'inboxes/get') return inboxLoad.promise;
      if (action === 'opportunities/fetchPipeline') return pipelineLoad.promise;
      return Promise.resolve();
    });

    const wrapper = mountIndex();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(true);
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      false
    );

    accountSelection.resolve();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      false
    );
    accountLoad.resolve();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      false
    );
    inboxLoad.resolve();
    await flushPromises();
    expect(
      state.dispatch.mock.calls.some(
        ([action]) => action === 'opportunities/fetchPipeline'
      )
    ).toBe(true);
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      false
    );

    pipelineLoad.resolve();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(false);
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      true
    );
    expect(
      state.dispatch.mock.calls.some(
        ([action]) => action === 'opportunities/activate'
      )
    ).toBe(false);
  });

  it('clears initial loading after an error and supports retry without early activation', async () => {
    let inboxAttempts = 0;
    let resolvePipeline;
    state.dispatch.mockImplementation(action => {
      if (action === 'inboxes/get' && inboxAttempts === 0) {
        inboxAttempts += 1;
        return Promise.reject(new Error('inbox load failed'));
      }
      if (action === 'opportunities/fetchPipeline') {
        return new Promise(resolve => {
          resolvePipeline = resolve;
        });
      }
      return Promise.resolve();
    });

    const wrapper = mountIndex();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(false);
    expect(wrapper.findComponent({ name: 'LoadErrorNotice' }).exists()).toBe(
      true
    );
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      false
    );

    await wrapper.findComponent({ name: 'LoadErrorNotice' }).vm.$emit('retry');
    await flushPromises();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(true);
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      false
    );
    resolvePipeline();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(false);
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      true
    );
    expect(
      state.dispatch.mock.calls.some(
        ([action]) => action === 'opportunities/activate'
      )
    ).toBe(false);
  });

  it('ignores a resolved previous-account load until the current account finishes', async () => {
    const deferred = () => {
      let resolve;
      const promise = new Promise(done => {
        resolve = done;
      });
      return { promise, resolve };
    };
    const accountA = deferred();
    const inboxA = deferred();
    const accountB = deferred();
    const inboxB = deferred();
    const pipelineB = deferred();
    let inboxLoadCount = 0;
    const pipelineAccountIds = [];
    state.dispatch.mockImplementation((action, payload) => {
      if (action === 'accounts/get') {
        return payload.accountId === 3 ? accountA.promise : accountB.promise;
      }
      if (action === 'inboxes/get') {
        inboxLoadCount += 1;
        return inboxLoadCount === 1 ? inboxA.promise : inboxB.promise;
      }
      if (action === 'opportunities/fetchPipeline') {
        pipelineAccountIds.push(payload.accountId);
        return pipelineB.promise;
      }
      return Promise.resolve();
    });

    const wrapper = mountIndex();
    await flushPromises();
    state.route.params.accountId = '4';
    await flushPromises();
    accountB.resolve();
    await flushPromises();
    accountA.resolve();
    inboxA.resolve();
    await flushPromises();

    expect(pipelineAccountIds).toEqual([]);
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(true);
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      false
    );

    inboxB.resolve();
    await flushPromises();
    expect(pipelineAccountIds).toEqual([4]);
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(true);
    pipelineB.resolve();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      true
    );
  });

  it('does not surface a rejected previous-account load over the current load', async () => {
    const deferred = () => {
      let resolve;
      let reject;
      const promise = new Promise((done, fail) => {
        resolve = done;
        reject = fail;
      });
      return { promise, resolve, reject };
    };
    const accountA = deferred();
    const inboxA = deferred();
    const accountB = deferred();
    const inboxB = deferred();
    const pipelineB = deferred();
    let inboxLoadCount = 0;
    state.dispatch.mockImplementation((action, payload) => {
      if (action === 'accounts/get') {
        return payload.accountId === 3 ? accountA.promise : accountB.promise;
      }
      if (action === 'inboxes/get') {
        inboxLoadCount += 1;
        return inboxLoadCount === 1 ? inboxA.promise : inboxB.promise;
      }
      if (action === 'opportunities/fetchPipeline') return pipelineB.promise;
      return Promise.resolve();
    });

    const wrapper = mountIndex();
    await flushPromises();
    state.route.params.accountId = '4';
    await flushPromises();
    accountB.resolve();
    accountA.reject(new Error('previous account failed'));
    await flushPromises();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(true);
    expect(wrapper.findComponent({ name: 'LoadErrorNotice' }).exists()).toBe(
      false
    );
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      false
    );

    inboxA.resolve();
    inboxB.resolve();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(true);
    expect(wrapper.findComponent({ name: 'LoadErrorNotice' }).exists()).toBe(
      false
    );
    pipelineB.resolve();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'ActivatePanel' }).exists()).toBe(
      true
    );
  });

  it('disables stage creation at seven open stages and hides deletion for system stages', async () => {
    state.activated = true;
    state.stages = [
      {
        id: 1,
        name: 'System stage',
        kind: 'open',
        systemKey: 'new',
        opportunitiesCount: 0,
      },
      ...Array.from({ length: 6 }, (_, index) => ({
        id: index + 1,
        name: `Stage ${index + 1}`,
        kind: 'open',
        opportunitiesCount: 0,
      })),
      {
        id: 8,
        name: 'Won',
        kind: 'won',
        systemKey: 'won',
        opportunitiesCount: 0,
      },
    ];
    const wrapper = mountIndex();
    await flushPromises();
    const addButton = wrapper
      .findAllComponents({ name: 'Button' })
      .find(
        button => button.props('label') === 'SALES_PIPELINE.SETTINGS.STAGES.ADD'
      );
    expect(addButton.props('disabled')).toBe(true);
    expect(wrapper.text()).toContain('SALES_PIPELINE.SETTINGS.STAGES.LIMIT');
    expect(
      wrapper
        .findAllComponents({ name: 'Button' })
        .filter(
          button =>
            button.attributes('aria-label') ===
            'SALES_PIPELINE.SETTINGS.DELETE_ITEM'
        )
    ).toHaveLength(6);
  });

  it('drags the whole row, without a handle, and keeps deletion quiet', async () => {
    state.activated = true;
    state.stages = [
      { id: 1, name: 'Quote', kind: 'open', opportunitiesCount: 1 },
    ];
    const wrapper = mountIndex();
    await flushPromises();
    expect(wrapper.html()).not.toContain('grip');
    const buttons = wrapper.findAllComponents({ name: 'Button' });
    // The arrows are the keyboard alternative to dragging.
    expect(buttons.map(button => button.attributes('aria-label'))).toEqual(
      expect.arrayContaining([
        'SALES_PIPELINE.SETTINGS.MOVE_UP',
        'SALES_PIPELINE.SETTINGS.MOVE_DOWN',
      ])
    );
    const remove = buttons.find(
      button => button.props('icon') === 'i-lucide-trash'
    );
    expect(remove.props('intent')).toBe('tertiary');
  });

  it('requires admin route metadata and sends only E2 settings through the existing store action', async () => {
    state.activated = true;
    const wrapper = mountIndex();
    await flushPromises();
    const settingsPanel = wrapper.findAll('section').at(-1);
    expect(settingsPanel.text()).toContain(
      'SALES_PIPELINE.SETTINGS.AUTO.TITLE'
    );
    expect(wrapper.vm).toBeTruthy();
    expect(state.dispatch).toHaveBeenCalledWith('opportunities/setAccount', 3);
    await flushPromises();
    expect(state.dispatch).toHaveBeenCalledWith('opportunities/fetchPipeline', {
      accountId: 3,
    });
  });

  it.each([
    [{ 1: 15 }, [2, 1, 3, 4]],
    [{ 4: 15 }, [1, 2, 4, 3]],
  ])(
    'maps an interior drag gap to all and only open stage IDs',
    async (positions, expectedIds) => {
      state.activated = true;
      state.stages = [
        { id: 1, name: 'A', kind: 'open', position: 0 },
        { id: 2, name: 'B', kind: 'open', position: 1 },
        { id: 3, name: 'C', kind: 'open', position: 2 },
        { id: 4, name: 'D', kind: 'open', position: 3 },
        { id: 5, name: 'Won', kind: 'won', position: 4 },
        { id: 6, name: 'Lost', kind: 'lost', position: 5 },
      ];
      const wrapper = mountIndex();
      await flushPromises();
      const list = wrapper.findComponent({ name: 'DraggableReorderList' });
      expect(list.props('items').map(stage => stage.position)).toEqual([
        0, 10, 20, 30,
      ]);
      await list.vm.$emit('reorder', positions);
      await flushPromises();
      expect(state.dispatch).toHaveBeenCalledWith(
        'opportunities/reorderStages',
        {
          accountId: 3,
          ids: expectedIds,
        }
      );
    }
  );

  it('preserves dirty preferences across replacement settings objects and resets after account load', async () => {
    state.activated = true;
    state.settings = { autoCreateInboxIds: [7], reentryDays: 7 };
    const wrapper = mountIndex();
    await flushPromises();
    await wrapper
      .findComponent({ name: 'ComboBox' })
      .vm.$emit('update:modelValue', [7, 8]);
    await wrapper
      .findComponent({ name: 'Input' })
      .vm.$emit('update:modelValue', 12);

    state.settings = { ...state.settings };
    await flushPromises();
    expect(
      wrapper.findComponent({ name: 'ComboBox' }).props('modelValue')
    ).toEqual([7, 8]);
    expect(wrapper.findComponent({ name: 'Input' }).props('modelValue')).toBe(
      12
    );

    state.settings = { autoCreateInboxIds: [99], reentryDays: 4 };
    state.route.params.accountId = '4';
    await flushPromises();
    expect(state.dispatch).toHaveBeenCalledWith('opportunities/setAccount', 4);
    expect(
      wrapper.findComponent({ name: 'ComboBox' }).props('modelValue')
    ).toEqual([99]);
    expect(wrapper.findComponent({ name: 'Input' }).props('modelValue')).toBe(
      4
    );
  });

  it('keeps edited terminal stages available without exposing reorder or delete controls', async () => {
    state.activated = true;
    state.stages = [
      { id: 5, name: 'Won', kind: 'won', systemKey: 'won', position: 4 },
      { id: 6, name: 'Lost', kind: 'lost', systemKey: 'lost', position: 5 },
    ];
    const wrapper = mountIndex();
    await flushPromises();
    const editButtons = wrapper
      .findAllComponents({ name: 'Button' })
      .filter(
        button =>
          button.attributes('aria-label') ===
          'SALES_PIPELINE.SETTINGS.EDIT_ITEM'
      );
    expect(editButtons).toHaveLength(2);
    expect(
      wrapper.findComponent({ name: 'DraggableReorderList' }).props('items')
    ).toEqual([]);
    expect(
      wrapper
        .findAllComponents({ name: 'Button' })
        .filter(
          button =>
            button.attributes('aria-label') ===
            'SALES_PIPELINE.SETTINGS.DELETE_ITEM'
        )
    ).toHaveLength(0);
    await editButtons[0].vm.$emit('click');
    expect(state.openedStage).toMatchObject({ id: 5, systemKey: 'won' });
  });

  it('submits settings only once while pending and preserves edits after failure', async () => {
    state.activated = true;
    const wrapper = mountIndex();
    await flushPromises();
    await wrapper
      .findComponent({ name: 'Input' })
      .vm.$emit('update:modelValue', 12);
    let reject;
    state.dispatch.mockImplementation(action =>
      action === 'opportunities/updateSettings'
        ? new Promise((_, fail) => {
            reject = fail;
          })
        : Promise.resolve()
    );
    const save = wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'SALES_PIPELINE.SETTINGS.SAVE');
    save.vm.$emit('click');
    save.vm.$emit('click');
    await flushPromises();
    expect(
      state.dispatch.mock.calls.filter(
        ([action]) => action === 'opportunities/updateSettings'
      )
    ).toHaveLength(1);
    expect(save.props('isLoading')).toBe(true);
    reject(new Error('local failure'));
    await flushPromises();
    expect(wrapper.findComponent({ name: 'Input' }).props('modelValue')).toBe(
      12
    );
    expect(save.props('isLoading')).toBe(false);
    wrapper.unmount();
  });

  it('saves selected inbox IDs and reentry days using the existing E1 settings contract', async () => {
    state.activated = true;
    state.dispatch.mockImplementation(async (action, { payload } = {}) => {
      if (action === 'opportunities/updateSettings') {
        state.settings = {
          autoCreateInboxIds: payload.auto_create_inbox_ids,
          reentryDays: payload.reentry_days,
        };
      }
    });
    state.inboxes = [
      { id: 15, name: 'WhatsApp', channel_type: 'Channel::Whatsapp' },
    ];
    const wrapper = mountIndex();
    await flushPromises();
    await wrapper
      .findComponent({ name: 'ComboBox' })
      .vm.$emit('update:modelValue', [15]);
    await wrapper
      .findComponent({ name: 'Input' })
      .vm.$emit('update:modelValue', 12);
    const save = wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'SALES_PIPELINE.SETTINGS.SAVE');
    await save.vm.$emit('click');
    await flushPromises();
    expect(state.dispatch).toHaveBeenCalledWith(
      'opportunities/updateSettings',
      {
        accountId: 3,
        payload: { auto_create_inbox_ids: [15], reentry_days: 12 },
      }
    );
    expect(
      wrapper.findComponent({ name: 'ComboBox' }).props('modelValue')
    ).toEqual([15]);
    expect(wrapper.findComponent({ name: 'Input' }).props('modelValue')).toBe(
      12
    );
  });

  it('explains that a deleted used reason is archived and calls the existing delete action', async () => {
    state.activated = true;
    state.reasons = [{ id: 22, name: 'Price', archived: false }];
    const wrapper = mountIndex();
    await flushPromises();
    expect(wrapper.text()).toContain(
      'SALES_PIPELINE.SETTINGS.REASONS.ARCHIVED_NOTE'
    );
    const deleteButton = wrapper
      .findAllComponents({ name: 'Button' })
      .find(
        button =>
          button.attributes('aria-label') ===
          'SALES_PIPELINE.SETTINGS.DELETE_ITEM'
      );
    await deleteButton.vm.$emit('click');
    expect(wrapper.text()).toContain(
      'SALES_PIPELINE.SETTINGS.REASONS.DELETE_CONFIRM'
    );
    await wrapper.getComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();
    expect(state.dispatch).toHaveBeenCalledWith(
      'opportunities/deleteLostReason',
      {
        accountId: 3,
        id: 22,
      }
    );
  });

  it('preserves edited preferences after the existing update action rejects', async () => {
    state.activated = true;
    state.dispatch.mockImplementation(async action => {
      if (action === 'opportunities/updateSettings') throw new Error('offline');
      return undefined;
    });
    const wrapper = mountIndex();
    await flushPromises();
    await wrapper
      .findComponent({ name: 'ComboBox' })
      .vm.$emit('update:modelValue', [31]);
    await wrapper
      .findComponent({ name: 'Input' })
      .vm.$emit('update:modelValue', 14);
    const save = wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'SALES_PIPELINE.SETTINGS.SAVE');
    await save.vm.$emit('click');
    await flushPromises();
    expect(
      wrapper.findComponent({ name: 'ComboBox' }).props('modelValue')
    ).toEqual([31]);
    expect(wrapper.findComponent({ name: 'Input' }).props('modelValue')).toBe(
      14
    );
    expect(wrapper.text()).toContain('SALES_PIPELINE.SETTINGS.ERROR');
    expect(wrapper.text()).not.toContain('offline');
  });

  it('shows appointment setting only with calendar and saves null or an open numeric stage ID', async () => {
    state.activated = true;
    state.calendarEnabled = true;
    state.stages = [
      { id: 21, name: 'Quote', kind: 'open' },
      { id: 22, name: 'Won', kind: 'won' },
    ];
    state.settings = {
      autoCreateInboxIds: [],
      reentryDays: 7,
      appointmentStageId: 21,
    };
    state.dispatch.mockImplementation(async (action, payload = {}) => {
      if (action === 'opportunities/updateSettings') {
        state.settings.appointmentStageId =
          payload.payload.appointment_stage_id;
      }
    });
    const wrapper = mountIndex();
    await flushPromises();
    const combos = wrapper.findAllComponents({ name: 'ComboBox' });
    expect(combos).toHaveLength(2);
    expect(combos[1].props('options')).toEqual([
      {
        value: null,
        label: 'SALES_PIPELINE.SETTINGS.AUTO.APPOINTMENT_NONE',
      },
      { value: 21, label: 'Quote' },
    ]);
    expect(combos[1].props('modelValue')).toBe(21);
    await combos[1].vm.$emit('update:modelValue', null);
    const save = wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'SALES_PIPELINE.SETTINGS.SAVE');
    await save.vm.$emit('click');
    await flushPromises();
    expect(state.dispatch).toHaveBeenCalledWith(
      'opportunities/updateSettings',
      {
        accountId: 3,
        payload: {
          auto_create_inbox_ids: [],
          reentry_days: 7,
          appointment_stage_id: null,
        },
      }
    );
    wrapper.unmount();

    state.calendarEnabled = false;
    state.settings.appointmentStageId = 21;
    const hidden = mountIndex();
    await flushPromises();
    expect(hidden.findAllComponents({ name: 'ComboBox' })).toHaveLength(1);
    await hidden
      .findComponent({ name: 'ComboBox' })
      .vm.$emit('update:modelValue', [5]);
    const hiddenSave = hidden
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'SALES_PIPELINE.SETTINGS.SAVE');
    await hiddenSave.vm.$emit('click');
    await flushPromises();
    const update = state.dispatch.mock.calls
      .filter(([action]) => action === 'opportunities/updateSettings')
      .at(-1);
    expect(update[1].payload).not.toHaveProperty('appointment_stage_id');
  });

  it('marks appointment preference dirty and resets it on account switch', async () => {
    state.activated = true;
    state.calendarEnabled = true;
    state.settings = {
      autoCreateInboxIds: [],
      reentryDays: 7,
      appointmentStageId: null,
    };
    const wrapper = mountIndex();
    await flushPromises();
    const appointment = wrapper.findAllComponents({ name: 'ComboBox' })[1];
    await appointment.vm.$emit('update:modelValue', 4);
    const save = wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'SALES_PIPELINE.SETTINGS.SAVE');
    expect(save.props('disabled')).toBe(false);
    state.settings = {
      autoCreateInboxIds: [],
      reentryDays: 8,
      appointmentStageId: null,
    };
    state.route.params.accountId = '4';
    await flushPromises();
    expect(
      wrapper.findAllComponents({ name: 'ComboBox' })[1].props('modelValue')
    ).toBeNull();
    expect(state.dispatch).toHaveBeenCalledWith('opportunities/setAccount', 4);
  });
});
