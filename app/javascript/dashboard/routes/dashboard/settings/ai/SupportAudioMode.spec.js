import { ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import SupportAudioMode from './SupportAudioMode.vue';
import en from 'dashboard/i18n/locale/en/generalSettings.json';
import es from 'dashboard/i18n/locale/es/generalSettings.json';
import settingsEn from 'dashboard/i18n/locale/en/settings.json';
import settingsEs from 'dashboard/i18n/locale/es/settings.json';

const mocks = vi.hoisted(() => ({
  currentAccount: null,
  updateAccount: vi.fn(),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: mocks.currentAccount,
    updateAccount: mocks.updateAccount,
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const SelectMenu = {
  props: ['options', 'modelValue', 'label'],
  emits: ['update:modelValue'],
  template: `<div>
    <span data-testid="current">{{ label }}</span>
    <button v-for="o in options" :key="o.value" :data-value="o.value" @click="$emit('update:modelValue', o.value)">{{ o.label }}</button>
  </div>`,
};
const render = (locale = 'es') =>
  mount(SupportAudioMode, {
    global: {
      stubs: { SelectMenu },
      plugins: [
        createI18n({
          legacy: false,
          locale,
          messages: {
            en: { ...en, ...settingsEn },
            es: { ...es, ...settingsEs },
          },
        }),
      ],
    },
  });

describe('SupportAudioMode', () => {
  beforeEach(() => {
    mocks.currentAccount = ref({
      settings: { audio_transcription_mode: 'button' },
    });
    mocks.updateAccount.mockReset();
    useAlert.mockReset();
  });

  it('offers the three existing choices in each language and shows the saved one', () => {
    const wrapper = render('es');
    expect(wrapper.findAll('button').map(b => b.text())).toEqual([
      'Apagado',
      'Solo con el botón',
      'Automático al abrir',
    ]);
    expect(wrapper.get('[data-testid="current"]').text()).toBe(
      'Solo con el botón'
    );
    expect(
      render('en')
        .findAll('button')
        .map(b => b.text())
    ).toEqual(['Off', 'Only with the button', 'Automatic when opened']);
  });

  it('falls back to the button when the account has no saved choice', () => {
    mocks.currentAccount = ref({ settings: {} });
    expect(render().get('[data-testid="current"]').text()).toBe(
      'Solo con el botón'
    );
  });

  it('saves another choice through the account setting', async () => {
    mocks.updateAccount.mockResolvedValue();
    const wrapper = render();
    await wrapper.get('[data-value="automatic"]').trigger('click');
    await flushPromises();
    expect(mocks.updateAccount).toHaveBeenCalledExactlyOnceWith({
      audio_transcription_mode: 'automatic',
    });
    expect(useAlert).toHaveBeenCalledWith('Ajuste de audios guardado');
  });

  it('goes back to the saved choice when saving fails', async () => {
    mocks.updateAccount.mockRejectedValue(new Error('500'));
    const wrapper = render();
    await wrapper.get('[data-value="off"]').trigger('click');
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith(
      'No se pudo guardar el ajuste de audios'
    );
    expect(wrapper.get('[data-testid="current"]').text()).toBe(
      'Solo con el botón'
    );
  });
});
