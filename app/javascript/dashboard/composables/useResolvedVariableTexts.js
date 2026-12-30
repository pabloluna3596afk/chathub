import { computed, ref, toValue, watch } from 'vue';
import VariablesAPI from 'dashboard/api/variables';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';

export const useResolvedVariableTexts = (texts, context, inboxId) => {
  const results = ref({});
  const failed = ref(false);
  const { run, abort, isPending } = useAbortableRequest();
  const payload = computed(() => {
    const records = toValue(context);
    if (!records) return null;
    const record = {};
    if (records.contact?.id) record.contact_id = Number(records.contact.id);
    if (records.conversation?.id)
      record.conversation_id = Number(records.conversation.id);
    if (toValue(inboxId)) record.inbox_id = Number(toValue(inboxId));
    return {
      surface: 'message',
      contexts: [record],
      texts: [...new Set(toValue(texts).filter(text => text.includes('{{')))],
    };
  });
  watch(
    payload,
    async request => {
      abort();
      results.value = {};
      failed.value = false;
      if (!request?.texts.length) return;
      try {
        const response = await run(signal =>
          VariablesAPI.preview(request, signal)
        );
        if (!response) return;
        results.value = Object.fromEntries(
          request.texts.map((text, index) => [
            text,
            response.data.results[0][index],
          ])
        );
      } catch {
        failed.value = true;
      }
    },
    { immediate: true }
  );
  return { results, failed, isPending };
};
