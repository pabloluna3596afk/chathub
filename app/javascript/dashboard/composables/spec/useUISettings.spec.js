import { ref } from 'vue';
import {
  useUISettings,
  DEFAULT_CONVERSATION_SIDEBAR_ITEMS_ORDER,
  DEFAULT_CONTACT_SIDEBAR_ITEMS_ORDER,
} from 'dashboard/composables/useUISettings';

// Mocking the store composables
const mockDispatch = vi.fn();

const getUISettingsMock = ref({
  is_ct_labels_open: true,
  conversation_sidebar_items_order: DEFAULT_CONVERSATION_SIDEBAR_ITEMS_ORDER,
  contact_sidebar_items_order: DEFAULT_CONTACT_SIDEBAR_ITEMS_ORDER,
  editor_message_key: 'enter',
  channel_email_quoted_reply_enabled: true,
});

vi.mock('dashboard/composables/store', () => ({
  useStoreGetters: () => ({
    getUISettings: getUISettingsMock,
  }),
  useStore: () => ({
    dispatch: mockDispatch,
  }),
}));

describe('useUISettings', () => {
  beforeEach(() => {
    mockDispatch.mockClear();
  });

  it('returns uiSettings', () => {
    const { uiSettings } = useUISettings();
    expect(uiSettings.value).toEqual({
      is_ct_labels_open: true,
      conversation_sidebar_items_order:
        DEFAULT_CONVERSATION_SIDEBAR_ITEMS_ORDER,
      contact_sidebar_items_order: DEFAULT_CONTACT_SIDEBAR_ITEMS_ORDER,
      editor_message_key: 'enter',
      channel_email_quoted_reply_enabled: true,
    });
  });

  it('updates UI settings correctly', () => {
    const { updateUISettings } = useUISettings();
    updateUISettings({ enter_to_send_enabled: true });
    expect(mockDispatch).toHaveBeenCalledWith('updateUISettings', {
      uiSettings: {
        enter_to_send_enabled: true,
        is_ct_labels_open: true,
        conversation_sidebar_items_order:
          DEFAULT_CONVERSATION_SIDEBAR_ITEMS_ORDER,
        contact_sidebar_items_order: DEFAULT_CONTACT_SIDEBAR_ITEMS_ORDER,
        editor_message_key: 'enter',
        channel_email_quoted_reply_enabled: true,
      },
    });
  });

  it('makes the most recently opened conversation panel exclusive', () => {
    const { updateUISettings } = useUISettings();
    getUISettingsMock.value.is_contact_sidebar_open = true;
    updateUISettings({ is_copilot_panel_open: true });
    expect(mockDispatch.mock.lastCall[1].uiSettings).toMatchObject({
      is_copilot_panel_open: true,
      is_contact_sidebar_open: false,
    });
    getUISettingsMock.value.is_copilot_panel_open = true;
    updateUISettings({ is_contact_sidebar_open: true });
    expect(mockDispatch.mock.lastCall[1].uiSettings).toMatchObject({
      is_copilot_panel_open: false,
      is_contact_sidebar_open: true,
    });
    delete getUISettingsMock.value.is_contact_sidebar_open;
    delete getUISettingsMock.value.is_copilot_panel_open;
  });

  it('resolves conflicting saved preferences on initial render', () => {
    const { uiSettings } = useUISettings();
    getUISettingsMock.value.is_contact_sidebar_open = true;
    getUISettingsMock.value.is_copilot_panel_open = true;
    expect(uiSettings.value.is_contact_sidebar_open).toBe(false);
    expect(uiSettings.value.is_copilot_panel_open).toBe(true);
    delete getUISettingsMock.value.is_contact_sidebar_open;
    delete getUISettingsMock.value.is_copilot_panel_open;
  });

  it('toggles sidebar UI state correctly', () => {
    const { toggleSidebarUIState } = useUISettings();
    toggleSidebarUIState('is_ct_labels_open');
    expect(mockDispatch).toHaveBeenCalledWith('updateUISettings', {
      uiSettings: {
        is_ct_labels_open: false,
        conversation_sidebar_items_order:
          DEFAULT_CONVERSATION_SIDEBAR_ITEMS_ORDER,
        contact_sidebar_items_order: DEFAULT_CONTACT_SIDEBAR_ITEMS_ORDER,
        editor_message_key: 'enter',
        channel_email_quoted_reply_enabled: true,
      },
    });
  });

  it('returns correct conversation sidebar items order', () => {
    const { conversationSidebarItemsOrder } = useUISettings();
    expect(conversationSidebarItemsOrder.value).toEqual(
      DEFAULT_CONVERSATION_SIDEBAR_ITEMS_ORDER
    );
  });

  it('returns correct contact sidebar items order', () => {
    const { contactSidebarItemsOrder } = useUISettings();
    expect(contactSidebarItemsOrder.value).toEqual(
      DEFAULT_CONTACT_SIDEBAR_ITEMS_ORDER
    );
  });

  it('returns correct value for isContactSidebarItemOpen', () => {
    const { isContactSidebarItemOpen } = useUISettings();
    expect(isContactSidebarItemOpen('is_ct_labels_open')).toBe(true);
    expect(isContactSidebarItemOpen('non_existent_key')).toBe(false);
  });

  it('sets signature flag for inbox correctly', () => {
    const { setSignatureFlagForInbox } = useUISettings();
    setSignatureFlagForInbox('email', true);
    expect(mockDispatch).toHaveBeenCalledWith('updateUISettings', {
      uiSettings: {
        is_ct_labels_open: true,
        conversation_sidebar_items_order:
          DEFAULT_CONVERSATION_SIDEBAR_ITEMS_ORDER,
        contact_sidebar_items_order: DEFAULT_CONTACT_SIDEBAR_ITEMS_ORDER,
        email_signature_enabled: true,
        editor_message_key: 'enter',
        channel_email_quoted_reply_enabled: true,
      },
    });
  });

  it('fetches signature flag from UI settings correctly', () => {
    const { fetchSignatureFlagFromUISettings } = useUISettings();
    expect(fetchSignatureFlagFromUISettings('email')).toBe(undefined);
  });

  it('sets quoted reply flag for inbox correctly', () => {
    const { setQuotedReplyFlagForInbox } = useUISettings();
    setQuotedReplyFlagForInbox('Channel::Email', false);
    expect(mockDispatch).toHaveBeenCalledWith('updateUISettings', {
      uiSettings: {
        is_ct_labels_open: true,
        conversation_sidebar_items_order:
          DEFAULT_CONVERSATION_SIDEBAR_ITEMS_ORDER,
        contact_sidebar_items_order: DEFAULT_CONTACT_SIDEBAR_ITEMS_ORDER,
        editor_message_key: 'enter',
        channel_email_quoted_reply_enabled: false,
      },
    });
  });

  it('fetches quoted reply flag from UI settings correctly', () => {
    const { fetchQuotedReplyFlagFromUISettings } = useUISettings();
    expect(fetchQuotedReplyFlagFromUISettings('Channel::Email')).toBe(true);
  });

  it('returns correct value for isEditorHotKeyEnabled when editor_message_key is configured', () => {
    getUISettingsMock.value.enter_to_send_enabled = false;
    const { isEditorHotKeyEnabled } = useUISettings();
    expect(isEditorHotKeyEnabled('enter')).toBe(true);
    expect(isEditorHotKeyEnabled('cmd_enter')).toBe(false);
  });

  it('returns correct value for isEditorHotKeyEnabled when editor_message_key is not configured', () => {
    getUISettingsMock.value.editor_message_key = undefined;
    const { isEditorHotKeyEnabled } = useUISettings();
    expect(isEditorHotKeyEnabled('enter')).toBe(false);
    expect(isEditorHotKeyEnabled('cmd_enter')).toBe(true);
  });

  it('handles non-existent keys', () => {
    const {
      isContactSidebarItemOpen,
      fetchSignatureFlagFromUISettings,
      isEditorHotKeyEnabled,
    } = useUISettings();
    expect(isContactSidebarItemOpen('non_existent_key')).toBe(false);
    expect(fetchSignatureFlagFromUISettings('non_existent_key')).toBe(
      undefined
    );
    expect(isEditorHotKeyEnabled('non_existent_key')).toBe(false);
  });
});

describe('openSalePanel', () => {
  it('shows a sale section the person had hidden, in place of Copilot', () => {
    getUISettingsMock.value = {
      is_copilot_panel_open: true,
      is_sales_opportunity_open: false,
      conversation_sidebar_visible_items: ['macros'],
      conversation_sidebar_items_order: [{ name: 'sales_opportunity' }],
    };
    useUISettings().openSalePanel();
    expect(mockDispatch.mock.lastCall[1].uiSettings).toMatchObject({
      is_copilot_panel_open: false,
      is_contact_sidebar_open: true,
      is_sales_opportunity_open: true,
      conversation_sidebar_visible_items: ['macros', 'sales_opportunity'],
    });
  });
});

describe('sale sidebar preference migration', () => {
  beforeEach(() => {
    getUISettingsMock.value = {};
    mockDispatch.mockClear();
  });
  it('defaults to visible, third after macros and open', () => {
    const prefs = useUISettings();
    expect(prefs.conversationSidebarItemsOrder.value[2]).toEqual({
      name: 'sales_opportunity',
    });
    expect(prefs.conversationSidebarVisibleItems.value).toContain(
      'sales_opportunity'
    );
    expect(prefs.isContactSidebarItemOpen('is_sales_opportunity_open')).toBe(
      true
    );
    prefs.toggleSidebarUIState('is_sales_opportunity_open');
    expect(
      mockDispatch.mock.lastCall[1].uiSettings.is_sales_opportunity_open
    ).toBe(false);
  });
  it('inserts an unknown sale after saved macros without reordering existing sections', () => {
    const oldOrder = [
      { name: 'contact_notes' },
      { name: 'macros' },
      { name: 'conversation_actions' },
    ];
    getUISettingsMock.value = {
      conversation_sidebar_items_order: oldOrder,
      conversation_sidebar_visible_items: ['macros'],
    };
    const prefs = useUISettings();
    expect(prefs.conversationSidebarItemsOrder.value.slice(0, 4)).toEqual([
      oldOrder[0],
      oldOrder[1],
      { name: 'sales_opportunity' },
      oldOrder[2],
    ]);
    expect(prefs.isConversationSidebarItemVisible('sales_opportunity')).toBe(
      true
    );
    expect(prefs.conversationSidebarVisibleItems.value).toEqual([
      'macros',
      'sales_opportunity',
    ]);
    expect(oldOrder).toHaveLength(3);
  });
  it('preserves explicit hiding and collapsed state once sale is known', () => {
    getUISettingsMock.value = {
      conversation_sidebar_items_order: [{ name: 'sales_opportunity' }],
      conversation_sidebar_visible_items: [],
      is_sales_opportunity_open: false,
    };
    const prefs = useUISettings();
    expect(prefs.conversationSidebarVisibleItems.value).not.toContain(
      'sales_opportunity'
    );
    expect(prefs.isContactSidebarItemOpen('is_sales_opportunity_open')).toBe(
      false
    );
  });
  it('persists migration when saving an order and respects later explicit hiding', () => {
    getUISettingsMock.value = {
      conversation_sidebar_items_order: [{ name: 'macros' }],
      conversation_sidebar_visible_items: ['macros'],
    };
    const prefs = useUISettings();
    prefs.setConversationSidebarItemsOrder(
      prefs.conversationSidebarItemsOrder.value
    );
    getUISettingsMock.value = mockDispatch.mock.lastCall[1].uiSettings;
    expect(prefs.conversationSidebarVisibleItems.value).toContain(
      'sales_opportunity'
    );
    prefs.toggleConversationSidebarItemVisibility('sales_opportunity');
    getUISettingsMock.value = mockDispatch.mock.lastCall[1].uiSettings;
    expect(prefs.conversationSidebarVisibleItems.value).not.toContain(
      'sales_opportunity'
    );
  });
  it('persists known order when hiding the migrated section before dragging', () => {
    getUISettingsMock.value = {
      conversation_sidebar_visible_items: ['macros'],
    };
    const prefs = useUISettings();
    prefs.toggleConversationSidebarItemVisibility('sales_opportunity');
    getUISettingsMock.value = mockDispatch.mock.lastCall[1].uiSettings;
    expect(prefs.conversationSidebarItemsOrder.value[2].name).toBe(
      'sales_opportunity'
    );
    expect(prefs.conversationSidebarVisibleItems.value).toEqual(['macros']);
  });
});
