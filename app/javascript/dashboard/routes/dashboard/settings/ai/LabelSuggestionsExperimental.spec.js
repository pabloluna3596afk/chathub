import { ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import LabelSuggestionsExperimental from './LabelSuggestionsExperimental.vue';
import en from 'dashboard/i18n/locale/en/settings.json';
import es from 'dashboard/i18n/locale/es/settings.json';

const mocks = vi.hoisted(() => ({
  getPanel: vi.fn(),
  updateAccount: vi.fn(),
  push: vi.fn(),
  open: vi.fn(),
  close: vi.fn(),
}));
vi.mock('dashboard/api/captain/labelSuggestions', () => ({
  default: { getPanel: (...args) => mocks.getPanel(...args) },
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    updateAccount: mocks.updateAccount,
    accountScopedRoute: name => ({ name }),
    currentAccount: ref({}),
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-router', () => ({ useRouter: () => ({ push: mocks.push }) }));

const label = (id, status, tenths = null, examples = 20) => ({
  label_id: id,
  title: `etiqueta ${id}`,
  color: '#1f93ff',
  examples,
  attempts: tenths === null ? 0 : 25,
  tenths,
  status,
});
const panel = (extra = {}) => ({
  available: true,
  mode: 'off',
  status: 'studying',
  reason: null,
  goal_tenths: 8,
  overall_tenths: 7,
  overall_attempts: 40,
  learned_conversations: 240,
  ready_count: 1,
  labels_total: 3,
  labels: [
    label(1, 'ready', 9),
    label(2, 'studying', 6),
    label(3, 'few_examples', null, 2),
  ],
  ...extra,
});

const Dialog = {
  emits: ['confirm'],
  setup(_, { expose }) {
    expose({ open: mocks.open, close: mocks.close });
  },
  template: '<div data-testid="dialog"><slot /></div>',
};
const Button = {
  props: ['label'],
  emits: ['click'],
  template:
    '<button type="button" @click="$emit(\'click\')">{{ label }}</button>',
};
const render = async (locale = 'es') => {
  const wrapper = mount(LabelSuggestionsExperimental, {
    global: {
      stubs: { Dialog, Button },
      plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
    },
  });
  await flushPromises();
  return wrapper;
};

describe('Experimental: suggest labels', () => {
  beforeEach(() => {
    mocks.getPanel.mockReset();
    mocks.updateAccount.mockReset().mockResolvedValue();
    mocks.push.mockReset();
    mocks.open.mockReset();
    mocks.close.mockReset();
    useAlert.mockReset();
  });

  it('does not appear when the account cannot use it', async () => {
    mocks.getPanel.mockResolvedValue({ data: { available: false } });
    const wrapper = await render();
    expect(wrapper.find('[data-testid="label-suggestions"]').exists()).toBe(
      false
    );
  });

  it('shows what the server says: studying, accuracy, learned chats and the label list', async () => {
    mocks.getPanel.mockResolvedValue({ data: panel() });
    const wrapper = await render();
    expect(wrapper.get('[data-testid="label-suggestions-badge"]').text()).toBe(
      'Estudiando'
    );
    expect(
      wrapper.get('[data-testid="label-suggestions-accuracy"]').text()
    ).toBe('Hoy acierta 7 de cada 10');
    expect(wrapper.text()).toContain('Aprendió de 240 chats');
    expect(wrapper.text()).toContain('Meta: 8');
    const rows = wrapper.findAll('[data-testid="label-suggestions-row"]');
    const cells = rows.map(r =>
      r.findAll(':scope > span').map(cell => cell.text())
    );
    expect(cells).toEqual([
      ['etiqueta 1', '9 de cada 10', 'Lista'],
      ['etiqueta 2', '6 de cada 10', 'Estudiando'],
      ['etiqueta 3', 'Pocos ejemplos', 'Estudiando'],
    ]);
  });

  it('does not invent an accuracy before there is an attempt', async () => {
    mocks.getPanel.mockResolvedValue({
      data: panel({
        overall_tenths: null,
        overall_attempts: 0,
        labels: [label(1, 'studying', null)],
      }),
    });
    const wrapper = await render();
    expect(
      wrapper.get('[data-testid="label-suggestions-accuracy"]').text()
    ).toBe('Aún no hay suficientes chats para medirlo');
    expect(wrapper.text()).toContain('Sin medir');
    expect(wrapper.text()).not.toContain('de cada 10');
  });

  it('shows five labels and "see all" for the rest', async () => {
    const labels = Array.from({ length: 8 }, (_, i) =>
      label(i + 1, 'studying')
    );
    mocks.getPanel.mockResolvedValue({ data: panel({ labels }) });
    const wrapper = await render();
    expect(
      wrapper.findAll('[data-testid="label-suggestions-row"]')
    ).toHaveLength(5);
    await wrapper
      .get('[data-testid="label-suggestions-see-all"]')
      .trigger('click');
    expect(
      wrapper.findAll('[data-testid="label-suggestions-row"]')
    ).toHaveLength(8);
  });

  it('explains an account with fewer than two labels and links to create them', async () => {
    mocks.getPanel.mockResolvedValue({
      data: panel({ reason: 'few_labels', labels: [label(1, 'studying')] }),
    });
    const wrapper = await render();
    expect(
      wrapper.get('[data-testid="label-suggestions-few-labels"]').text()
    ).toContain('Necesita al menos 2 etiquetas');
    expect(
      wrapper.find('[data-testid="label-suggestions-activate"]').exists()
    ).toBe(false);
    await wrapper
      .get('[data-testid="label-suggestions-few-labels"] button')
      .trigger('click');
    expect(mocks.push).toHaveBeenCalledWith({ name: 'labels_list' });
  });

  it('"Activar" opens the dialog', async () => {
    mocks.getPanel.mockResolvedValue({ data: panel() });
    const wrapper = await render();
    await wrapper
      .get('[data-testid="label-suggestions-activate"]')
      .trigger('click');
    expect(mocks.open).toHaveBeenCalled();
  });

  it('when active shows the badge, can change the mode and can turn it off', async () => {
    mocks.getPanel
      .mockResolvedValueOnce({
        data: panel({ mode: 'ready', status: 'active' }),
      })
      .mockResolvedValueOnce({ data: panel() });
    const wrapper = await render();
    expect(wrapper.get('[data-testid="label-suggestions-badge"]').text()).toBe(
      'Activa'
    );
    expect(
      wrapper.get('[data-testid="label-suggestions-activate"]').text()
    ).toBe('Cambiar');
    await wrapper.get('[data-testid="label-suggestions-off"]').trigger('click');
    await flushPromises();
    expect(mocks.updateAccount).toHaveBeenCalledWith({
      label_suggestion_mode: 'off',
    });
    expect(wrapper.get('[data-testid="label-suggestions-badge"]').text()).toBe(
      'Estudiando'
    );
  });

  it('says so when it could not be saved', async () => {
    mocks.getPanel.mockResolvedValue({ data: panel() });
    mocks.updateAccount.mockRejectedValue(new Error('x'));
    const wrapper = await render();
    wrapper
      .findComponent({ name: 'LabelSuggestionsDialog' })
      .vm.$emit('confirm', 'all');
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith(
      'No se pudo guardar. Intenta de nuevo.'
    );
  });

  it('is available in English', async () => {
    mocks.getPanel.mockResolvedValue({ data: panel() });
    const wrapper = await render('en');
    expect(
      wrapper.get('[data-testid="label-suggestions-accuracy"]').text()
    ).toBe('Today it gets 7 out of 10 right');
  });
});
