import { computed, ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import Index from './Index.vue';
import en from 'dashboard/i18n/locale/en/settings.json';
import es from 'dashboard/i18n/locale/es/settings.json';
import generalEs from 'dashboard/i18n/locale/es/generalSettings.json';

const mocks = vi.hoisted(() => ({
  enabled: null,
  accountId: null,
  account: null,
  breakdown: vi.fn(),
  usage: vi.fn(),
  fetchLimits: vi.fn(),
  limits: null,
}));

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key =>
    computed(() =>
      key === 'getCurrentAccountId'
        ? mocks.accountId.value
        : () => mocks.enabled.value
    ),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: mocks.account }),
}));
vi.mock('dashboard/composables/useCaptain', () => ({
  useCaptain: () => ({
    internalLimits: ref(mocks.limits),
    usagePeriodEnd: ref(''),
    fetchLimits: mocks.fetchLimits,
  }),
}));
vi.mock('dashboard/api/captain/usageBreakdown', () => ({
  default: { getUsageBreakdown: (...args) => mocks.breakdown(...args) },
}));
vi.mock('dashboard/api/aiUsage', () => ({
  default: { get: (...args) => mocks.usage(...args) },
}));

const task = (feature, mode, units, extra = {}) => ({
  feature,
  mode,
  units,
  title: `Title ${feature}`,
  description: `Sentence ${feature}`,
  control: null,
  ...extra,
});
const rows = [
  task('contact_attributes', 'auto', 86),
  task('conversation_completion', 'auto', 61, {
    control: 'assistant_settings',
  }),
  task('audio_transcription', 'on_request', 98, { control: 'audio_mode' }),
  task('label_suggestion', 'on_request', 24),
  task('website_analysis', 'other', 5),
  task('widget_quiet', 'other', 0),
];
const stubs = {
  SupportTasksUsage: {
    props: ['loading', 'mode', 'spentTotal'],
    template:
      '<div data-testid="usage" :data-loading="loading" :data-mode="mode" :data-spent="spentTotal" />',
  },
  SupportTemplateCap: { template: '<li data-testid="cap" />' },
  SupportAudioMode: { template: '<div data-testid="audio" />' },
  LabelSuggestionsExperimental: {
    template: '<section data-testid="experimental" />',
  },
};
const render = async (locale = 'es') => {
  const wrapper = mount(Index, {
    global: {
      stubs,
      plugins: [
        createI18n({
          legacy: false,
          locale,
          messages: { en, es: { ...es, ...generalEs } },
        }),
      ],
    },
  });
  await flushPromises();
  return wrapper;
};

describe('Support tasks page', () => {
  beforeEach(() => {
    mocks.enabled = ref(true);
    mocks.accountId = ref(1);
    mocks.account = ref({ settings: { audio_transcription_mode: 'button' } });
    mocks.limits = { consumed: 10, totalCount: 500 };
    mocks.fetchLimits.mockReset();
    mocks.breakdown.mockReset().mockResolvedValue({
      data: { buckets: { internal: rows } },
    });
    mocks.usage.mockReset().mockResolvedValue({
      data: {
        period_end: '2027-01-01T00:00:00Z',
        bag_modes: { internal: 'included' },
      },
    });
  });

  it('is titled Support tasks and asks the server for the idle tasks too', async () => {
    const wrapper = await render();
    expect(wrapper.get('h1').text()).toBe('Tareas de apoyo');
    expect(mocks.breakdown).toHaveBeenCalledWith({
      bucket: 'internal',
      include_idle: true,
    });
  });

  it('groups the tasks in the three sections and the maximum', async () => {
    const wrapper = await render();
    expect(wrapper.findAll('h2').map(h => h.text())).toEqual([
      'Las hace sola',
      'Cuando tu equipo lo pide',
      'Otras',
      'Máximo por día',
    ]);
    expect(
      wrapper.find('[data-testid="support-task-contact_attributes"]').exists()
    ).toBe(true);
    expect(
      wrapper.find('[data-testid="support-task-audio_transcription"]').exists()
    ).toBe(true);
    expect(
      wrapper.find('[data-testid="support-task-website_analysis"]').exists()
    ).toBe(true);
    expect(
      wrapper.find('[data-testid="support-task-widget_quiet"]').exists()
    ).toBe(false);
    expect(wrapper.find('[data-testid="cap"]').exists()).toBe(true);
  });

  it('has no switches: none of the tasks has a setting that stops the spending', async () => {
    const wrapper = await render();
    expect(wrapper.find('[role="switch"]').exists()).toBe(false);
  });

  it.each([
    ['off', 'No se transcriben.'],
    ['button', 'Copilot, cuando alguien lo pide.'],
    ['automatic', 'Los cortos, al abrir el chat.'],
  ])(
    'the audio row tells the truth when the mode is %s',
    async (mode, sentence) => {
      mocks.account = ref({ settings: { audio_transcription_mode: mode } });
      const wrapper = await render();
      const row = wrapper.get(
        '[data-testid="support-task-audio_transcription"]'
      );
      expect(row.text()).toContain(sentence);
      expect(row.text()).not.toContain('Sentence audio_transcription');
    }
  );

  it.each([
    [
      'button',
      true,
      'Copilot, cuando alguien lo pide. Captain, los que responde.',
    ],
    [
      'automatic',
      true,
      'Los cortos, al abrir el chat. Captain, los que responde.',
    ],
    ['off', true, 'No se transcriben.'],
    ['button', false, 'Copilot, cuando alguien lo pide.'],
  ])(
    'audio sentence for %s with Captain=%s',
    async (mode, captain, sentence) => {
      mocks.account = ref({ settings: { audio_transcription_mode: mode } });
      mocks.breakdown.mockResolvedValue({
        data: {
          buckets: {
            internal: [
              task('audio_transcription', 'on_request', 3, {
                control: 'audio_mode',
                captain,
              }),
            ],
          },
        },
      });
      const wrapper = await render();
      const text = wrapper
        .get('[data-testid="support-task-audio_transcription"]')
        .text();
      expect(text).toContain(sentence);
      if (!captain) expect(text).not.toContain('Captain');
    }
  );

  it('titles the group by when they spend', async () => {
    const wrapper = await render();
    expect(wrapper.text()).toContain('Gastan cuando se usan.');
    expect(wrapper.text()).not.toContain('pulsa el botón');
  });

  it('shows loading and then the rows', async () => {
    let resolve;
    mocks.breakdown.mockReturnValue(
      new Promise(r => {
        resolve = r;
      })
    );
    const wrapper = mount(Index, {
      global: {
        stubs,
        plugins: [
          createI18n({ legacy: false, locale: 'es', messages: { en, es } }),
        ],
      },
    });
    await flushPromises();
    expect(wrapper.find('[data-testid="support-loading"]').exists()).toBe(true);
    resolve({ data: { buckets: { internal: rows } } });
    await flushPromises();
    expect(wrapper.find('[data-testid="support-loading"]').exists()).toBe(
      false
    );
  });

  it('says so when there is nothing to show', async () => {
    mocks.breakdown.mockResolvedValue({ data: { buckets: { internal: [] } } });
    const wrapper = await render();
    expect(wrapper.get('[role="status"]').text()).toBe(
      'Aún no hay tareas para mostrar.'
    );
  });

  it('shows an error and tries again', async () => {
    mocks.breakdown.mockRejectedValueOnce(new Error('500'));
    const wrapper = await render();
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'No pudimos cargar las tareas de apoyo.'
    );
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
    expect(
      wrapper.find('[data-testid="support-task-contact_attributes"]').exists()
    ).toBe(true);
  });

  it('passes the bag mode so unlimited and not included are said', async () => {
    mocks.usage.mockResolvedValue({
      data: { bag_modes: { internal: 'unlimited' } },
    });
    const wrapper = await render();
    expect(wrapper.get('[data-testid="usage"]').attributes('data-mode')).toBe(
      'unlimited'
    );
  });

  it('shows nothing to load when Captain is not enabled', async () => {
    mocks.enabled.value = false;
    const wrapper = await render();
    expect(mocks.breakdown).not.toHaveBeenCalled();
    expect(wrapper.find('[data-testid="usage"]').exists()).toBe(false);
  });

  it('waits for the account when the page is opened directly, then loads once', async () => {
    mocks.enabled.value = false;
    const wrapper = await render();
    expect(mocks.breakdown).not.toHaveBeenCalled();
    mocks.enabled.value = true;
    await flushPromises();
    expect(mocks.breakdown).toHaveBeenCalledTimes(1);
    expect(wrapper.find('[data-testid="support-loading"]').exists()).toBe(
      false
    );
    expect(
      wrapper.find('[data-testid="support-task-contact_attributes"]').exists()
    ).toBe(true);
    mocks.enabled.value = false;
    mocks.enabled.value = true;
    await flushPromises();
    expect(mocks.breakdown).toHaveBeenCalledTimes(1);
  });

  it('loads again when the account changes', async () => {
    await render();
    expect(mocks.breakdown).toHaveBeenCalledTimes(1);
    mocks.accountId.value = 2;
    await flushPromises();
    expect(mocks.breakdown).toHaveBeenCalledTimes(2);
  });

  it('hands the added-up spend to the top bar', async () => {
    const wrapper = await render();
    expect(wrapper.get('[data-testid="usage"]').attributes('data-spent')).toBe(
      '274'
    );
  });

  it('speaks English', async () => {
    const wrapper = await render('en');
    expect(wrapper.findAll('h2').map(h => h.text())[0]).toBe(
      'Does them on its own'
    );
  });
});
