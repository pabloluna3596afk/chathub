import { ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AudioTranscription from './AudioTranscription.vue';
import en from 'dashboard/i18n/locale/en/generalSettings.json';
import es from 'dashboard/i18n/locale/es/generalSettings.json';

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

describe('AudioTranscription', () => {
  const mountComponent = locale =>
    mount(AudioTranscription, {
      global: {
        plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
      },
    });

  beforeEach(() => {
    mocks.currentAccount = ref({
      settings: { audio_transcription_mode: 'button' },
    });
    mocks.updateAccount.mockReset();
  });

  it.each([
    [
      'en',
      'Costs 1 internal action per 30 seconds, with text and summary included. Each audio is charged only once.',
      'Captain listens to the audios it answers, unless this is off.',
    ],
    [
      'es',
      'Cuesta 1 acción interna por cada 30 segundos, con texto y resumen incluidos. Cada audio se cobra una sola vez.',
      'Captain escucha los audios que responde, salvo que esté apagado.',
    ],
  ])(
    'explains the price and what Captain does in %s',
    (locale, note, captain) => {
      const wrapper = mountComponent(locale);

      expect(wrapper.text()).toContain(note);
      expect(wrapper.text()).toContain(captain);
      expect(wrapper.findAll('input[type="radio"]')).toHaveLength(3);
    }
  );

  it('selects the choice the server reports and saves another one', async () => {
    mocks.updateAccount.mockResolvedValue();
    const wrapper = mountComponent('es');
    expect(wrapper.get('input:checked').element.value).toBe('button');

    await wrapper.get('input[value="automatic"]').setValue(true);
    await flushPromises();
    expect(mocks.updateAccount).toHaveBeenCalledExactlyOnceWith({
      audio_transcription_mode: 'automatic',
    });
    expect(useAlert).toHaveBeenCalledWith('Ajuste de audios guardado');
  });

  it('goes back to the saved choice when saving fails', async () => {
    mocks.updateAccount.mockRejectedValue(new Error('500'));
    const wrapper = mountComponent('es');
    await wrapper.get('input[value="off"]').setValue(true);
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith(
      'No se pudo guardar el ajuste de audios'
    );
    expect(wrapper.get('input:checked').element.value).toBe('button');
  });
});
