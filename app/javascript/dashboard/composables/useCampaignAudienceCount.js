import { ref, onActivated, onDeactivated, onScopeDispose } from 'vue';
import { useDebounceFn } from '@vueuse/core';
import CampaignsAPI from 'dashboard/api/campaigns';
import { useAbortableRequest } from './useAbortableRequest';

const CONTACT_PREVIEW_LIMIT = 6;
const COUNT_DELAY = 700;

const mergeBatch = (previous, batch) => {
  const omissions = new Map(
    previous.omissions.map(item => [item.field, { ...item }])
  );
  batch.omissions.forEach(item => {
    const saved = omissions.get(item.field);
    omissions.set(item.field, {
      ...item,
      count: (saved?.count ?? 0) + item.count,
      contacts: [...(saved?.contacts ?? []), ...item.contacts].slice(
        0,
        CONTACT_PREVIEW_LIMIT
      ),
    });
  });
  return {
    processed: previous.processed + batch.processed,
    receivable: previous.receivable + batch.receivable,
    omissions: [...omissions.values()],
    sample_contact_id: previous.sample_contact_id ?? batch.sample_contact_id,
    next_cursor: batch.next_cursor,
    complete: batch.next_cursor === null,
  };
};

export function useCampaignAudienceCount() {
  const result = ref(null);
  const summary = ref(null);
  const isCounting = ref(false);
  const hasError = ref(false);
  const request = useAbortableRequest();
  let input = null;
  let inputKey = null;
  let active = true;

  const cancel = () => {
    request.abort();
    isCounting.value = false;
  };
  const run = async () => {
    if (!active || !input || summary.value?.complete || request.isPending.value)
      return;
    hasError.value = false;
    isCounting.value = true;
    let ownedSignal;
    try {
      await request.run(async signal => {
        ownedSignal = signal;
        do {
          // Each cursor comes from the preceding confirmed response.
          // eslint-disable-next-line no-await-in-loop
          const { data } = await CampaignsAPI.previewAudience(
            {
              ...input,
              previewMode: 'count',
              cursor: summary.value.next_cursor,
            },
            { signal }
          );
          if (signal.aborted) return;
          summary.value = mergeBatch(summary.value, data.delivery);
          result.value = {
            ...data,
            template_preview: data.template_preview?.contact
              ? data.template_preview
              : result.value?.template_preview,
          };
        } while (!summary.value.complete);
      });
    } catch {
      if (!ownedSignal?.aborted) hasError.value = true;
    } finally {
      if (!ownedSignal?.aborted) isCounting.value = false;
    }
  };
  const schedule = useDebounceFn(run, COUNT_DELAY);
  const setInput = (value, key) => {
    cancel();
    input = value?.templateParams ? value : null;
    hasError.value = false;
    if (inputKey !== key || !input) {
      inputKey = key;
      result.value = null;
      summary.value = input
        ? { processed: 0, receivable: 0, omissions: [], next_cursor: null }
        : null;
    }
    if (!input || summary.value.complete) return;
    isCounting.value = true;
    schedule();
  };
  onDeactivated(() => {
    active = false;
    cancel();
  });
  onActivated(() => {
    const wasInactive = !active;
    active = true;
    if (wasInactive && input && !hasError.value) run();
  });
  onScopeDispose(() => {
    active = false;
    cancel();
  });
  return { result, summary, isCounting, hasError, setInput, retry: run };
}
