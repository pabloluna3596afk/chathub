import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import OnboardingAPI from 'dashboard/api/onboarding';
import en from 'dashboard/i18n/locale/en/onboarding.json';
import es from 'dashboard/i18n/locale/es/onboarding.json';
import AssistantSetup from '../AssistantSetup.vue';

const state = vi.hoisted(() => ({
  account: null,
  dispatch: vi.fn(),
  finish: vi.fn(),
  push: vi.fn(),
}));
vi.mock('dashboard/api/onboarding');
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: { value: state.account },
    accountId: { value: 1 },
    finishOnboarding: state.finish,
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: state.dispatch }),
}));
vi.mock('vue-router', () => ({ useRouter: () => ({ push: state.push }) }));

describe('Assistant registration step', () => {
  let wrapper;
  let assistant;
  let i18n;

  beforeEach(() => {
    vi.clearAllMocks();
    window.localStorage.clear();
    state.account = {
      id: 1,
      name: 'Acme',
      custom_attributes: {
        business_type: 'appointments',
        onboarding_step: 'assistant',
      },
    };
    assistant = {
      id: 42,
      name: 'Asistente de Acme',
      config: {},
      inbox_ids: [],
    };
    state.dispatch.mockResolvedValue(true);
    state.finish.mockResolvedValue(true);
    state.push.mockResolvedValue(true);
    OnboardingAPI.getAssistant.mockImplementation(async () => ({
      data: { available: true, assistant },
    }));
    OnboardingAPI.saveAssistant.mockImplementation(async body => ({
      data: { assistant: { ...assistant, name: body.name } },
    }));
    i18n = createI18n({ legacy: false, locale: 'es', messages: { en, es } });
  });

  const render = async () => {
    wrapper = mount(AssistantSetup, {
      global: {
        plugins: [i18n],
        stubs: {
          OnboardingShell: {
            template:
              '<div><slot/><slot name="footer"/><slot name="preview"/></div>',
          },
          AssistantPreview: true,
        },
      },
    });
    await flushPromises();
  };

  afterEach(() => wrapper?.unmount());

  it('continues without editing the existing assistant and never shows Plan', async () => {
    await render();
    expect(wrapper.get('#assistant-name').element.value).toBe(assistant.name);
    expect(wrapper.get('details').attributes('open')).toBeUndefined();
    expect(wrapper.find('[data-testid="onboarding-plan"]').exists()).toBe(
      false
    );
    await wrapper.get('#assistant-form').trigger('submit');
    await flushPromises();
    expect(OnboardingAPI.saveAssistant).toHaveBeenCalledWith(
      expect.objectContaining({
        name: assistant.name,
        tone: 'friendly',
        tasks: ['questions', 'requests', 'information', 'handoff'],
        goal: expect.stringContaining('Pedir datos para la cita'),
      })
    );
    expect(state.finish).toHaveBeenCalledWith({ onboarding_step: 'assistant' });
    expect(state.push).toHaveBeenCalledWith({
      name: 'onboarding_inbox_setup',
      params: { accountId: 1 },
    });
  });

  it.each(['appointments', 'commerce', 'services', 'other'])(
    'composes the goal from %s buttons and optional details',
    async type => {
      state.account.custom_attributes.business_type = type;
      await render();
      const button = wrapper
        .findAll('fieldset button')
        .find(node => node.text() === es.ONBOARDING_THREE.TASKS[type].requests);
      await button.trigger('click');
      await wrapper.get('textarea').setValue('Atendemos de lunes a viernes');
      await wrapper.get('#assistant-form').trigger('submit');
      await flushPromises();
      const body = OnboardingAPI.saveAssistant.mock.calls[0][0];
      expect(body.tasks).not.toContain('requests');
      expect(body.goal).not.toContain(es.ONBOARDING_THREE.TASKS[type].requests);
      expect(body.goal).toContain('Atendemos de lunes a viernes');
    }
  );

  it('restores saved selections and a custom name when returning from WhatsApp', async () => {
    assistant.name = 'Valentina';
    assistant.config.onboarding = {
      tasks: ['questions'],
      details: 'Solo productos confirmados',
      tone: 'brief',
    };
    await render();
    await wrapper.get('#assistant-form').trigger('submit');
    await flushPromises();
    expect(OnboardingAPI.saveAssistant).toHaveBeenCalledWith(
      expect.objectContaining({
        name: 'Valentina',
        tasks: ['questions'],
        tone: 'brief',
        details: 'Solo productos confirmados',
      })
    );
  });

  it('normalizes the optional website using the existing account endpoint', async () => {
    await render();
    await wrapper.get('#assistant-website').setValue('acme.example');
    await wrapper.get('#assistant-form').trigger('submit');
    await flushPromises();
    expect(state.dispatch).toHaveBeenCalledWith('accounts/update', {
      website: 'https://acme.example',
    });
  });

  it('skips the assistant for a plan without Captain without attempting a save', async () => {
    OnboardingAPI.getAssistant.mockResolvedValue({
      data: { available: false, assistant: null },
    });
    await render();
    expect(state.finish).toHaveBeenCalledWith({ onboarding_step: 'assistant' });
    expect(state.push).toHaveBeenCalledWith({
      name: 'onboarding_inbox_setup',
      params: { accountId: 1 },
    });
    expect(OnboardingAPI.saveAssistant).not.toHaveBeenCalled();
  });

  it.each(['load', 'save'])(
    'offers a working continuation after a %s error',
    async failure => {
      if (failure === 'load')
        OnboardingAPI.getAssistant.mockRejectedValue(new Error('network'));
      else OnboardingAPI.saveAssistant.mockRejectedValue(new Error('network'));
      await render();
      if (failure === 'save') {
        await wrapper.get('#assistant-form').trigger('submit');
        await flushPromises();
        expect(wrapper.get('#assistant-name').element.value).toBe(
          assistant.name
        );
      }
      expect(state.finish).not.toHaveBeenCalled();
      await wrapper
        .get('[data-testid="continue-without-changes"]')
        .trigger('click');
      await flushPromises();
      expect(state.finish).toHaveBeenCalledWith({
        onboarding_step: 'assistant',
      });
    }
  );

  it('ignores a pending Plan stored by the old registration', async () => {
    window.localStorage.setItem('onboarding_plan::1', 'true');
    await render();
    expect(OnboardingAPI.getAssistant).toHaveBeenCalled();
    expect(wrapper.find('[data-testid="onboarding-plan"]').exists()).toBe(
      false
    );
    await wrapper.get('#assistant-form').trigger('submit');
    await flushPromises();
    expect(state.finish).toHaveBeenCalledWith({ onboarding_step: 'assistant' });
  });

  it('preserves a maximum-length goal saved by the previous registration', async () => {
    assistant.config.onboarding = { goal: 'a'.repeat(2000), tone: 'friendly' };
    await render();
    await wrapper.get('#assistant-form').trigger('submit');
    await flushPromises();
    expect(OnboardingAPI.saveAssistant).toHaveBeenCalledWith(
      expect.objectContaining({
        goal: 'a'.repeat(2000),
        details: 'a'.repeat(2000),
        tasks: [],
      })
    );
  });

  it('explains oversized details and allows continuing without those changes', async () => {
    await render();
    await wrapper.get('textarea').setValue('a'.repeat(2000));
    await wrapper.get('#assistant-form').trigger('submit');
    await flushPromises();
    expect(OnboardingAPI.saveAssistant).not.toHaveBeenCalled();
    expect(wrapper.text()).toContain(es.ONBOARDING_THREE.GOAL_TOO_LONG);
    await wrapper
      .get('[data-testid="continue-without-changes"]')
      .trigger('click');
    await flushPromises();
    expect(state.finish).toHaveBeenCalledWith({ onboarding_step: 'assistant' });
  });

  it('retains an already active legacy assistant and continues without rewriting it', async () => {
    assistant.inbox_ids = [7];
    await render();
    expect(wrapper.get('#assistant-name').element.disabled).toBe(true);
    await wrapper.get('#assistant-form').trigger('submit');
    await flushPromises();
    expect(OnboardingAPI.saveAssistant).not.toHaveBeenCalled();
    expect(state.finish).toHaveBeenCalledWith({ onboarding_step: 'assistant' });
  });
});
