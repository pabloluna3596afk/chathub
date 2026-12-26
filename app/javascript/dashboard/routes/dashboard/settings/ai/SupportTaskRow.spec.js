import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import SupportTaskRow from './SupportTaskRow.vue';
import en from 'dashboard/i18n/locale/en/settings.json';
import es from 'dashboard/i18n/locale/es/settings.json';

const push = vi.hoisted(() => vi.fn());
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountScopedRoute: (name, params) => ({ name, params }),
  }),
}));

const task = extra => ({
  feature: 'contact_attributes',
  title: 'Guardar lo que cuenta el cliente',
  description: 'Por ejemplo, su ciudad.',
  mode: 'auto',
  control: null,
  units: 86,
  ...extra,
});
const render = (props, locale = 'es') =>
  mount(SupportTaskRow, {
    props,
    global: {
      plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
      stubs: { SupportAudioMode: { template: '<div data-testid="audio" />' } },
    },
  });

describe('SupportTaskRow', () => {
  beforeEach(() => push.mockReset());

  it('shows name, sentence, spend and "Siempre activa" for an automatic task', () => {
    const wrapper = render({ task: task() });
    expect(wrapper.text()).toContain('Guardar lo que cuenta el cliente');
    expect(wrapper.text()).toContain('Por ejemplo, su ciudad.');
    expect(wrapper.get('[data-testid="spent"]').text()).toBe('86 este mes');
    expect(wrapper.get('[data-testid="always"]').text()).toBe('Siempre activa');
  });

  it('says "Siempre disponible" for a task someone asks for', () => {
    const wrapper = render({ task: task({ mode: 'on_request' }) }, 'es');
    expect(wrapper.get('[data-testid="always"]').text()).toBe(
      'Siempre disponible'
    );
  });

  it('puts spend and status on one line on a phone, with a dot between', () => {
    const wrapper = render({ task: task() });
    const line = wrapper.get('[data-testid="spent"]').element.parentElement;
    expect(line.className).toContain('flex');
    expect(line.textContent.replace(/\s+/g, ' ')).toContain(
      '86 este mes · Siempre activa'
    );
  });

  it('draws its own divider, because lists have no default border style', () => {
    const classes = render({ task: task() }).get('li').classes();
    expect(classes).toEqual(
      expect.arrayContaining(['border-b', 'border-solid', 'border-n-weak'])
    );
  });

  it('never shows a switch: no task has a working one', () => {
    const wrapper = render({ task: task() });
    expect(wrapper.find('[role="switch"]').exists()).toBe(false);
  });

  it('shows the audio selector for the audio task and the sentence it is given', () => {
    const wrapper = render({
      task: task({ mode: 'on_request', control: 'audio_mode' }),
      description: 'Copilot escucha cuando alguien lo pide.',
    });
    expect(wrapper.find('[data-testid="audio"]').exists()).toBe(true);
    expect(wrapper.find('[data-testid="always"]').exists()).toBe(false);
    expect(wrapper.text()).toContain('Copilot escucha cuando alguien lo pide.');
  });

  it('sends the closing task to the per-assistant settings', async () => {
    const wrapper = render({
      task: task({ control: 'assistant_settings' }),
    });
    await wrapper.get('button').trigger('click');
    expect(push).toHaveBeenCalledWith({
      name: 'captain_assistants_index',
      params: { navigationPath: 'captain_assistants_settings_system_index' },
    });
    expect(wrapper.find('[data-testid="always"]').exists()).toBe(false);
  });

  it('says label suggestions depend on the integration, never "always on"', () => {
    const wrapper = render({ task: task({ control: 'integration' }) });
    expect(wrapper.get('[data-testid="integration"]').text()).toBe(
      'Activa en Integraciones'
    );
    expect(wrapper.find('[data-testid="always"]').exists()).toBe(false);
  });

  it('claims nothing about the unclassified ones', () => {
    const wrapper = render({ task: task({ mode: 'other' }) });
    expect(wrapper.find('[data-testid="always"]').exists()).toBe(false);
  });

  it('speaks English', () => {
    const wrapper = render({ task: task({ title: 'Save' }) }, 'en');
    expect(wrapper.get('[data-testid="spent"]').text()).toBe('86 this month');
    expect(wrapper.get('[data-testid="always"]').text()).toBe('Always on');
  });
});
