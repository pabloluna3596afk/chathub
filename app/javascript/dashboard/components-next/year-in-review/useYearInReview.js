import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';

export const REVIEW_YEAR = 2026;

export const hasReviewActivity = review =>
  [
    review.total_conversations,
    review.replies_sent,
    review.private_notes_sent,
    review.resolved_conversations,
    review.csat?.total,
  ].some(value => value > 0);

export const useYearInReview = () => {
  const { uiSettings } = useUISettings();
  const accountId = useMapGetter('getCurrentAccountId');
  const review = computed(
    () =>
      uiSettings.value?.[`year_in_review_${accountId.value}_${REVIEW_YEAR}`] ||
      null
  );
  const isAvailable = computed(
    () => Boolean(review.value) && hasReviewActivity(review.value)
  );

  return { review, isAvailable };
};
