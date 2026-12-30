import Settings from '../Settings.vue';

vi.mock('@amplitude/analytics-browser', () => ({}));
vi.mock('dashboard/composables', async importOriginal => ({
  ...(await importOriginal()),
  useAlert: vi.fn(),
}));

const computeWhatsappUnauthorized = context =>
  Settings.computed.whatsappUnauthorized.call(context);

describe('Inbox Settings', () => {
  it('saves staged widget features while preserving an immediate configuration change', async () => {
    const dispatch = vi.fn().mockResolvedValue({});
    const context = {
      v$: { $touch: vi.fn(), $invalid: false },
      isAPIInbox: false,
      inbox: {
        selected_feature_flags: ['allow_mobile_webview', 'emoji_picker'],
      },
      widgetFeatureFlags: ['attachments'],
      selectedInboxName: 'Atención',
      widgetBuilderStorageKey: 'guardar-test-widget',
      currentInboxId: 7,
      $store: { dispatch },
      $t: key => key,
    };
    expect(await Settings.methods.updateInbox.call(context)).toBe(true);
    expect(dispatch).toHaveBeenCalledWith(
      'inboxes/updateInbox',
      expect.objectContaining({
        channel: expect.objectContaining({
          selectedFeatureFlags: ['allow_mobile_webview', 'attachments'],
        }),
      })
    );
  });
  it('shows WhatsApp reauthorization for embedded signup inboxes without checking account feature flags', () => {
    const isFeatureEnabledonAccount = vi.fn(() => false);

    const result = computeWhatsappUnauthorized({
      accountId: 1,
      isAWhatsAppCloudChannel: true,
      isEmbeddedSignupWhatsApp: true,
      isFeatureEnabledonAccount,
      isOnChatwootCloud: true,
      inbox: {
        reauthorization_required: true,
      },
    });

    expect(result).toBe(true);
    expect(isFeatureEnabledonAccount).not.toHaveBeenCalled();
  });

  it('does not show WhatsApp reauthorization for manual WhatsApp inboxes', () => {
    const result = computeWhatsappUnauthorized({
      isAWhatsAppCloudChannel: true,
      isEmbeddedSignupWhatsApp: false,
      inbox: {
        reauthorization_required: true,
      },
    });

    expect(result).toBe(false);
  });
});
