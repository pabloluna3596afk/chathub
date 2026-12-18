import { ref } from 'vue';
import { useSessionVerification } from '../useSessionVerification';

const webInbox = ref(true);
vi.mock('dashboard/composables/useInbox', () => ({
  useInbox: () => ({ isAWebWidgetInbox: webInbox }),
}));

describe('useSessionVerification', () => {
  it('reacts to the HMAC state of the selected web session', () => {
    webInbox.value = true;
    const chat = ref({ meta: { hmac_verified: false } });
    const { isUnverifiedSession } = useSessionVerification(chat);
    expect(isUnverifiedSession.value).toBe(true);
    chat.value = { meta: { hmac_verified: true } };
    expect(isUnverifiedSession.value).toBe(false);
  });

  it('does not label other channel identities as unverified web visitors', () => {
    webInbox.value = false;
    expect(useSessionVerification({ meta: {} }).isUnverifiedSession.value).toBe(
      false
    );
  });
});
