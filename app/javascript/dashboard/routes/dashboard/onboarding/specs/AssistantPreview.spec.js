import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import OnboardingAPI from 'dashboard/api/onboarding';
import CaptainAssistant from 'dashboard/api/captain/assistant';
import en from 'dashboard/i18n/locale/en/onboarding.json';
import es from 'dashboard/i18n/locale/es/onboarding.json';
import captainEn from 'dashboard/i18n/locale/en/integrations.json';
import captainEs from 'dashboard/i18n/locale/es/integrations.json';
import AssistantPreview from '../shared/AssistantPreview.vue';

vi.mock('dashboard/api/onboarding');
vi.mock('dashboard/api/captain/assistant');

describe('Registration assistant preview', () => {
  let wrapper;
  let assistant;
  let i18n;

  beforeEach(() => {
    vi.clearAllMocks();
    assistant = {
      id: 42,
      name: 'Valentina',
      config: { onboarding: { tone: 'brief' } },
      inbox_ids: [],
      paused_reason: null,
    };
    OnboardingAPI.getAssistant.mockImplementation(async () => ({
      data: { available: true, assistant },
    }));
    CaptainAssistant.playgroundUsage.mockResolvedValue({
      data: {
        test_usage: {
          uses_plan_pool: true,
          plan_kind: 'free',
          plan_remaining: 8,
          daily_total: 0,
        },
      },
    });
    CaptainAssistant.playground.mockResolvedValue({
      data: {
        response: 'Respuesta real del endpoint',
        test_usage: {
          uses_plan_pool: true,
          plan_kind: 'free',
          plan_remaining: 7,
          daily_total: 0,
        },
      },
    });
    i18n = createI18n({
      legacy: false,
      locale: 'es',
      messages: { en: { ...en, ...captainEn }, es: { ...es, ...captainEs } },
    });
  });

  const render = async props => {
    wrapper = mount(AssistantPreview, {
      props: { businessName: 'Acme', businessType: 'appointments', ...props },
      global: { plugins: [i18n] },
    });
    await flushPromises();
  };
  afterEach(() => wrapper?.unmount());

  it('labels the step-one sample and reacts to the business, tone and chosen help without calling AI', async () => {
    await render({ live: false });
    expect(OnboardingAPI.getAssistant).not.toHaveBeenCalled();
    expect(wrapper.text()).toContain(es.ONBOARDING_THREE.SAMPLE_LABEL);
    await wrapper.setProps({
      businessName: 'Sol',
      businessType: 'commerce',
      tone: 'professional',
    });
    expect(wrapper.text()).toContain('Sol');
    expect(wrapper.get('[data-testid="preview-sample"]').text()).toBe(
      es.ONBOARDING_THREE.SAMPLES.commerce.professional
    );
    await wrapper.setProps({ tasks: ['questions'] });
    expect(wrapper.get('[data-testid="preview-sample"]').text()).toBe(
      es.ONBOARDING_THREE.DEFAULT_GOAL
    );
  });

  it.each(['en', 'es'])(
    'uses the existing real-test endpoints and updates the quota in %s',
    async lang => {
      i18n.global.locale.value = lang;
      const prepare = vi.fn().mockResolvedValue(assistant);
      await render({ live: true, prepare });
      expect(CaptainAssistant.playgroundUsage).toHaveBeenCalledWith(42);
      await wrapper.get('input').setValue('Quiero una cita');
      await wrapper.get('form').trigger('submit');
      await flushPromises();
      expect(prepare).toHaveBeenCalledOnce();
      expect(CaptainAssistant.playground).toHaveBeenCalledWith({
        assistantId: 42,
        messageContent: 'Quiero una cita',
        messageHistory: [{ role: 'user', content: 'Quiero una cita' }],
      });
      expect(wrapper.text()).toContain('Respuesta real del endpoint');
      expect(wrapper.get('input').element.value).toBe('');
      expect(wrapper.text()).toContain('7');
    }
  );

  it('translates the reason again when the account language loads later', async () => {
    assistant.paused_reason = 'missing_key';
    i18n.global.locale.value = 'en';
    await render({ live: true });
    i18n.global.locale.value = 'es';
    await flushPromises();
    expect(wrapper.text()).toContain(
      es.ONBOARDING_THREE.TEST_PAUSED.missing_key
    );
  });

  it.each(['missing_key', 'quota_exhausted'])(
    'explains %s and does not offer a useless retry',
    async pausedReason => {
      assistant.paused_reason = pausedReason;
      await render({ live: true });
      expect(wrapper.text()).toContain(
        es.ONBOARDING_THREE.TEST_PAUSED[pausedReason]
      );
      expect(wrapper.find('input').exists()).toBe(false);
      expect(wrapper.find('button').exists()).toBe(false);
      expect(wrapper.text()).not.toContain(es.ONBOARDING_THREE.REAL_TEST);
      expect(CaptainAssistant.playground).not.toHaveBeenCalled();
    }
  );

  it('shows the plain real-test text and the remaining tests only when there is a limit', async () => {
    await render({ live: true });
    expect(wrapper.text()).toContain('Escríbele y te responderá de verdad.');
    expect(wrapper.text()).toContain('Te quedan 8 pruebas.');
    wrapper.unmount();
    CaptainAssistant.playgroundUsage.mockResolvedValue({
      data: { test_usage: { daily_total: null, plan_kind: 'paid' } },
    });
    await render({ live: true });
    expect(wrapper.text()).not.toContain('Te quedan');
  });

  it('prevents sends after the included allowance has run out', async () => {
    CaptainAssistant.playgroundUsage.mockResolvedValue({
      data: {
        test_usage: {
          uses_plan_pool: true,
          plan_kind: 'free',
          plan_remaining: 0,
          daily_total: 0,
        },
      },
    });
    await render({ live: true });
    expect(wrapper.find('input').exists()).toBe(false);
    expect(wrapper.text()).not.toContain(es.ONBOARDING_THREE.REAL_TEST);
    expect(wrapper.text()).toContain(
      es.ONBOARDING_THREE.TEST_PAUSED.quota_exhausted
    );
    expect(CaptainAssistant.playground).not.toHaveBeenCalled();
  });
});
