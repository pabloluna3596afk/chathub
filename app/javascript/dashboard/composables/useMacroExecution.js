import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert, useTrack } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';
import { requestConversationResolution } from './useResolutionRequest';
import { CONVERSATION_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';

// change_status is not offered by the macro builder, but the API accepts it and
// it resolves the conversation just like resolve_conversation does. Its param is
// stored as raw JSON, so the status can be the enum name or its integer value.
const RESOLVED_STATUSES = ['resolved', 1];

const resolvesConversation = macro =>
  macro.actions.some(
    ({ action_name: name, action_params: params }) =>
      name === 'resolve_conversation' ||
      (name === 'change_status' && RESOLVED_STATUSES.includes(params?.[0]))
  );

export function useMacroExecution() {
  const store = useStore();
  const { t } = useI18n();

  const executingMacroId = ref(null);
  const runMacro = async ({ macro, conversationId }, deferred = false) => {
    try {
      executingMacroId.value = macro.id;
      await store.dispatch('macros/execute', {
        macroId: macro.id,
        conversationIds: [conversationId],
      });
      useTrack(CONVERSATION_EVENTS.EXECUTED_A_MACRO);
      useAlert(t('MACROS.EXECUTE.EXECUTED_SUCCESSFULLY'));
      return true;
    } catch (error) {
      if (deferred) throw error;
      useAlert(t('MACROS.ERROR'));
      return false;
    } finally {
      executingMacroId.value = null;
    }
  };

  const execute = (macro, conversationId) => {
    const execution = { macro, conversationId };
    if (resolvesConversation(macro)) {
      requestConversationResolution(
        conversationId,
        store.getters.getCurrentAccountId,
        () => runMacro(execution, true)
      );
    } else runMacro(execution);
    return null;
  };
  return { executingMacroId, execute };
}
