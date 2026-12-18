import { ref } from 'vue';
import { config, flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en';
import es from 'dashboard/i18n/locale/es';
import { generateSnoozeSuggestions } from 'dashboard/helper/snoozeHelpers';
import { emitter } from 'shared/helpers/mitt';
import { CMD_SNOOZE_CONVERSATION } from 'dashboard/helper/commandbar/events';
import { GENERAL_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';
import CommandBar from '../commandbar.vue';

import { useCommandBar } from '@chatwoot/jumpbar';

const dispatch = vi.fn();
const track = vi.fn();

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));

vi.mock('dashboard/composables', () => ({
  useTrack: (...args) => track(...args),
}));

const hotKeySources = {
  goToAppearanceHotKeys: [{ id: 'appearance' }],
  inboxHotKeys: [{ id: 'inbox' }],
  goToCommandHotKeys: [{ id: 'goto' }],
  bulkActionsHotKeys: [
    { id: 'bulk' },
    { id: 'until_tomorrow', parent: 'bulk_action_snooze_conversation' },
  ],
  conversationHotKeys: [
    { id: 'conversation' },
    {
      id: 'snooze_conversation',
      title: 'Snooze',
      children: ['until_tomorrow'],
    },
    {
      id: 'snooze_notification',
      title: 'Snooze notification',
      children: ['until_tomorrow'],
    },
    { id: 'until_tomorrow', parent: 'snooze_conversation' },
    { id: 'until_tomorrow', parent: 'snooze_notification' },
    { id: 'until_tomorrow', parent: 'other_menu' },
  ],
  macroHotKeys: [{ id: 'execute_a_macro' }],
};

const pendingAttributes = ref(null);

vi.mock('dashboard/composables/commands/useAppearanceHotKeys', () => ({
  useAppearanceHotKeys: () => ({
    goToAppearanceHotKeys: ref(hotKeySources.goToAppearanceHotKeys),
  }),
}));

vi.mock('dashboard/composables/commands/useInboxHotKeys', () => ({
  useInboxHotKeys: () => ({ inboxHotKeys: ref(hotKeySources.inboxHotKeys) }),
}));

vi.mock('dashboard/composables/commands/useGoToCommandHotKeys', () => ({
  useGoToCommandHotKeys: paywalled => ({
    goToCommandHotKeys: ref(
      paywalled?.value
        ? [{ id: 'goto_billing' }]
        : hotKeySources.goToCommandHotKeys
    ),
  }),
}));

vi.mock('dashboard/composables/commands/useBulkActionsHotKeys', () => ({
  useBulkActionsHotKeys: () => ({
    bulkActionsHotKeys: ref(hotKeySources.bulkActionsHotKeys),
  }),
}));

vi.mock('dashboard/composables/commands/useConversationHotKeys', () => ({
  useConversationHotKeys: () => ({
    conversationHotKeys: ref(hotKeySources.conversationHotKeys),
  }),
}));

vi.mock('dashboard/composables/commands/useMacroHotKeys', () => ({
  useMacroHotKeys: () => ({
    macroHotKeys: ref(hotKeySources.macroHotKeys),
    pendingAttributes,
    submitPendingAttributes: vi.fn(),
    dismissPendingAttributes: vi.fn(),
  }),
}));

const suggestion = {
  label: 'tomorrow',
  formattedDate: 'Feb 3, 9:00 AM',
  resolve: () => 'resolved-date',
};

vi.mock('dashboard/helper/snoozeHelpers', () => ({
  generateSnoozeSuggestions: vi.fn(search => (search ? [suggestion] : [])),
}));

const bar = useCommandBar();
let actualSnooze;

beforeAll(async () => {
  actualSnooze = await vi.importActual('dashboard/helper/snoozeHelpers');
}, 30000);

describe('commandbar', () => {
  let wrapper;

  const mountCommandBar = async (props = {}) => {
    wrapper = mount(CommandBar, {
      props,
      global: {
        stubs: {
          CommandBar: {
            props: ['placeholder'],
            template: '<div :data-placeholder="placeholder" />',
          },
          ConversationResolveAttributesModal: true,
        },
      },
    });
    bar.open();
    await flushPromises();
  };

  const ids = () => bar.visible.value.map(item => item.id);
  const openSnooze = async (query = '') => {
    bar.open({ page: 'snooze_conversation', query });
    await flushPromises();
  };

  beforeEach(() => {
    dispatch.mockClear();
    track.mockClear();
  });

  afterEach(() => {
    bar.close();
    wrapper?.unmount();
  });

  it('registers existing account actions with the command palette', async () => {
    await mountCommandBar();
    expect(ids()).toEqual(
      expect.arrayContaining([
        'appearance',
        'inbox',
        'goto',
        'bulk',
        'conversation',
        'execute_a_macro',
      ])
    );
  });

  it('keeps paywalled accounts restricted to appearance and allowed navigation', async () => {
    await mountCommandBar({ isPaywalled: true });
    expect(ids()).toEqual(['appearance', 'goto_billing']);
  });

  it('shows the snooze prompt when opened from a conversation menu', async () => {
    await mountCommandBar();
    await openSnooze();
    expect(
      wrapper.find('[data-placeholder]').attributes('data-placeholder')
    ).toBe('COMMAND_BAR.SNOOZE_PLACEHOLDER');
    expect(ids()).toContain('snooze_conversation:until_tomorrow');
  });

  it.each([
    ['en', 'tomorrow'],
    ['es', 'mañana'],
  ])(
    'resolves %s snooze suggestions with the effective catalog',
    async (locale, search) => {
      const defaultPlugins = config.global.plugins;
      const i18n = createI18n({
        legacy: false,
        locale,
        fallbackLocale: false,
        messages: { en, es },
      });
      generateSnoozeSuggestions.mockImplementationOnce(
        actualSnooze.generateSnoozeSuggestions
      );
      config.global.plugins = [i18n];
      try {
        await mountCommandBar();
        await openSnooze(search);
        expect(generateSnoozeSuggestions).toHaveBeenLastCalledWith(
          search,
          expect.any(Date),
          { translations: i18n.global.tm('SNOOZE_PARSER'), locale }
        );
        const item = bar.visible.value.find(action =>
          action.id.endsWith(':dynamic_snooze_0')
        );
        expect(item.title.toLowerCase()).toContain(search);
        expect(item.section).toBe(
          i18n.global.t('COMMAND_BAR.SECTIONS.SNOOZE_CONVERSATION')
        );
      } finally {
        config.global.plugins = defaultPlugins;
      }
    }
  );

  it('replaces presets with parsed dates and restores them when the query is cleared', async () => {
    await mountCommandBar();
    await openSnooze('tomorrow');
    expect(ids()).toContain('snooze_conversation:dynamic_snooze_0');
    expect(ids()).not.toContain('snooze_conversation:until_tomorrow');
    bar.setQuery('');
    await flushPromises();
    expect(ids()).toContain('snooze_conversation:until_tomorrow');
  });

  it('emits the resolved date and tracks selection through the palette', async () => {
    const onSnooze = vi.fn();
    emitter.on(CMD_SNOOZE_CONVERSATION, onSnooze);
    try {
      await mountCommandBar();
      await openSnooze('tomorrow');
      bar.select(
        bar.visible.value.find(action =>
          action.id.endsWith(':dynamic_snooze_0')
        )
      );
      expect(onSnooze).toHaveBeenCalledWith('resolved-date');
      expect(dispatch).not.toHaveBeenCalledWith('setContextMenuChatId', null);
      expect(track).toHaveBeenCalledWith(
        GENERAL_EVENTS.COMMAND_BAR,
        expect.objectContaining({ action: 'tomorrow - Feb 3, 9:00 AM' })
      );
    } finally {
      emitter.off(CMD_SNOOZE_CONVERSATION, onSnooze);
    }
  });

  it('clears the context conversation on close', async () => {
    await mountCommandBar();
    bar.close();
    expect(dispatch).toHaveBeenCalledWith('setContextMenuChatId', null);
  });

  it('unregisters actions when the dashboard unmounts', async () => {
    await mountCommandBar();
    wrapper.unmount();
    wrapper = null;
    await flushPromises();
    bar.open();
    expect(ids()).toEqual([]);
  });
});
