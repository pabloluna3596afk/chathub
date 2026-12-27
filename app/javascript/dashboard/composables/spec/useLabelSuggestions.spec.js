import { ref } from 'vue';
import { useLabelSuggestions } from '../useLabelSuggestions';

const mocks = vi.hoisted(() => ({ account: null }));
vi.mock('vue', async importOriginal => ({
  ...(await importOriginal()),
  onMounted: vi.fn(),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => {
    if (key === 'integrations/getAppIntegrations') {
      return ref([
        {
          id: 'openai',
          hooks: [{ settings: { label_suggestion: true } }],
        },
      ]);
    }
    return ref({ id: 3 });
  },
  useStore: () => ({ dispatch: vi.fn() }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    isCloudFeatureEnabled: () => true,
    currentAccount: mocks.account,
  }),
}));
vi.mock('dashboard/api/captain/tasks', () => ({ default: {} }));

describe('useLabelSuggestions', () => {
  it('keeps upstream suggestion while our own switch is off', () => {
    mocks.account = ref({ settings: { label_suggestion_mode: 'off' } });
    expect(useLabelSuggestions().isLabelSuggestionFeatureEnabled.value).toBe(
      true
    );
    mocks.account = ref({ settings: {} });
    expect(useLabelSuggestions().isLabelSuggestionFeatureEnabled.value).toBe(
      true
    );
  });

  it.each(['ready', 'all'])(
    'steps aside when ChatHub suggests labels itself (%s), so two never show together',
    mode => {
      mocks.account = ref({ settings: { label_suggestion_mode: mode } });
      expect(useLabelSuggestions().isLabelSuggestionFeatureEnabled.value).toBe(
        false
      );
    }
  );
});
