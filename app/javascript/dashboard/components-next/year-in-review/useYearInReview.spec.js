import { ref } from 'vue';
import { hasReviewActivity, useYearInReview } from './useYearInReview';

const state = vi.hoisted(() => ({ account: null, settings: null }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => state.account,
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: state.settings }),
}));

describe('annual review availability', () => {
  it('reads only the selected account and year from profile data', () => {
    state.account = ref(1);
    state.settings = ref({
      year_in_review_1_2025: { total_conversations: 99 },
      year_in_review_1_2026: { total_conversations: 3, replies_sent: null },
      year_in_review_2_2026: { total_conversations: 7 },
    });
    const { review, isAvailable } = useYearInReview();

    expect(review.value.total_conversations).toBe(3);
    expect(review.value.replies_sent).toBeNull();
    expect(isAvailable.value).toBe(true);
    state.account.value = 2;
    expect(review.value.total_conversations).toBe(7);
    state.account.value = 3;
    expect(review.value).toBeNull();
    expect(isAvailable.value).toBe(false);
  });

  it('includes activity beyond assigned conversations without inventing data', () => {
    expect(
      hasReviewActivity({ total_conversations: 0, private_notes_sent: 2 })
    ).toBe(true);
    expect(
      hasReviewActivity({ total_conversations: 0, replies_sent: null })
    ).toBe(false);
  });
});
