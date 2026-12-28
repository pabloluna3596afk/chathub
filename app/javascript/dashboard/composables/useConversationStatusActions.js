import { ref, computed } from 'vue';
import { openCommandBar } from 'dashboard/helper/commandbar/openCommandBar';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import { useStore, useStoreGetters } from 'dashboard/composables/store';
import { useBusinessRulesStatusGuard } from 'dashboard/composables/useBusinessRulesStatusGuard';
import { useFormatBusinessRuleError } from 'dashboard/composables/useFormatBusinessRuleError';
import {
  requestConversationResolution,
  resolutionRequest,
  finishResolutionRequest,
} from 'dashboard/composables/useResolutionRequest';
import ConversationAPI from 'dashboard/api/conversations';
import wootConstants from 'dashboard/constants/globals';

export function useConversationStatusActions() {
  const store = useStore();
  const getters = useStoreGetters();
  const { t } = useI18n();
  const { checkStatusChange } = useBusinessRulesStatusGuard();
  const formatBusinessRuleError = useFormatBusinessRuleError();
  const isLoading = ref(false);
  const resolveAttributesModalRef = ref(null);
  const currentChat = computed(() => getters.getSelectedChat.value);
  const isPending = computed(
    () => currentChat.value?.status === wootConstants.STATUS_TYPE.PENDING
  );
  const isSnoozed = computed(
    () => currentChat.value?.status === wootConstants.STATUS_TYPE.SNOOZED
  );
  const showAdditionalActions = computed(
    () => !isPending.value && !isSnoozed.value
  );

  const performResolution = async (
    { attributes = {}, contactAttributes = {} } = {},
    intent = null
  ) => {
    const chat = currentChat.value;
    if (Object.keys(contactAttributes).length) {
      await store.dispatch('contacts/update', {
        id: chat.meta.sender.id,
        customAttributes: contactAttributes,
      });
    }
    if (intent?.action) {
      if (Object.keys(attributes).length)
        await store.dispatch('updateCustomAttributes', {
          conversationId: chat.id,
          customAttributes: attributes,
        });
      const { data } = await ConversationAPI.getClosureRequirements(chat.id);
      if (!data.allowed) {
        const error = new Error(t('BUSINESS_RULES.CLOSURE.BLOCKED_TITLE'));
        error.response = {
          status: 422,
          data: { errors: { status: data.errors } },
        };
        throw error;
      }
      await intent.action();
    } else {
      await store.dispatch('toggleStatus', {
        conversationId: chat.id,
        status: 'resolved',
        snoozedUntil: null,
        ...(Object.keys(attributes).length
          ? { customAttributes: attributes }
          : {}),
      });
      useAlert(t('CONVERSATION.CHANGE_STATUS'));
    }
    return true;
  };

  const prepareResolutionRequest = async intent => {
    const chat = currentChat.value;
    if (
      !intent ||
      String(intent.conversationId) !== String(chat?.id) ||
      String(intent.accountId) !== String(chat?.account_id)
    )
      return;
    isLoading.value = true;
    await store.dispatch('attributes/get');
    if (
      resolutionRequest.value !== intent ||
      currentChat.value?.id !== chat.id ||
      currentChat.value?.account_id !== chat.account_id
    ) {
      isLoading.value = false;
      return;
    }
    const guard = checkStatusChange(chat, 'resolved');
    const context = {
      id: chat.id,
      accountId: chat.account_id,
      status: 'resolved',
      conversation: chat,
      submit: async payload => {
        await performResolution(payload, intent);
        finishResolutionRequest(true, intent);
      },
      cancel: () => finishResolutionRequest(false, intent),
    };
    const open = async () =>
      resolveAttributesModalRef.value?.open(
        guard.requiredAttributes || guard.missingAttributes || [],
        chat.custom_attributes || {},
        context,
        chat.meta?.sender?.custom_attributes || {}
      );
    try {
      if (
        guard.missingAttributes?.length ||
        guard.needsAssignee ||
        guard.forbiddenLabels?.length
      )
        await open();
      else {
        try {
          await performResolution({}, intent);
          finishResolutionRequest(true, intent);
        } catch (error) {
          if (
            resolutionRequest.value !== intent ||
            currentChat.value?.id !== chat.id
          )
            return;
          await open();
          await resolveAttributesModalRef.value?.setError(error);
        }
      }
    } finally {
      isLoading.value = false;
    }
  };

  const toggleStatus = async (
    status,
    snoozedUntil = null,
    customAttributes = null
  ) => {
    if (status === 'resolved')
      return requestConversationResolution(
        currentChat.value.id,
        currentChat.value.account_id
      );
    isLoading.value = true;
    try {
      await store.dispatch('toggleStatus', {
        conversationId: currentChat.value.id,
        status,
        snoozedUntil,
        ...(customAttributes ? { customAttributes } : {}),
      });
      useAlert(t('CONVERSATION.CHANGE_STATUS'));
      return true;
    } catch (error) {
      useAlert(
        formatBusinessRuleError(
          error?.response?.data?.message || error.message
        ) || t('CONVERSATION.CHANGE_STATUS_FAILED')
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  };

  const handleResolveWithAttributes = async ({
    attributes,
    contactAttributes = {},
    context,
  }) => {
    if (!context) return false;
    if (!context.status || context.status === 'resolved')
      return performResolution({ attributes, contactAttributes });
    const chat = currentChat.value;
    if (Object.keys(contactAttributes).length)
      await store.dispatch('contacts/update', {
        id: chat.meta.sender.id,
        customAttributes: contactAttributes,
      });
    if (context.openSnoozeAfter) {
      await store.dispatch('updateCustomAttributes', {
        conversationId: chat.id,
        customAttributes: attributes,
      });
      openCommandBar({ page: 'snooze_conversation' });
    } else {
      await store.dispatch('toggleStatus', {
        conversationId: chat.id,
        status: context.status,
        snoozedUntil: context.snoozedUntil,
        customAttributes: attributes,
      });
    }
    return true;
  };

  const openForStatus = (
    status,
    snoozedUntil = null,
    openSnoozeAfter = false
  ) => {
    const chat = currentChat.value;
    const guard = checkStatusChange(chat, status);
    if (guard.needsAssignee || guard.forbiddenLabels?.length) {
      useAlert(
        guard.needsAssignee
          ? t('BUSINESS_RULES.STATUS_ERRORS.missing_assignee')
          : t('BUSINESS_RULES.STATUS_ERRORS.forbidden_label', {
              label: guard.forbiddenLabels[0],
            })
      );
      return true;
    }
    if (!guard.missingAttributes?.length) return false;
    resolveAttributesModalRef.value?.open(
      guard.requiredAttributes || guard.missingAttributes,
      chat.custom_attributes || {},
      {
        id: chat.id,
        status,
        snoozedUntil,
        openSnoozeAfter,
        conversation: chat,
        submit: handleResolveWithAttributes,
      },
      chat.meta?.sender?.custom_attributes || {}
    );
    return true;
  };
  const openSnoozeModal = () => {
    if (!openForStatus('snoozed', null, true))
      openCommandBar({ page: 'snooze_conversation' });
  };
  const attemptStatusChange = (status, snoozedUntil = null) => {
    if (status === 'resolved')
      return requestConversationResolution(
        currentChat.value.id,
        currentChat.value.account_id
      );
    if (openForStatus(status, snoozedUntil)) return Promise.resolve(false);
    return toggleStatus(status, snoozedUntil);
  };
  return {
    currentChat,
    isLoading,
    isPending,
    isSnoozed,
    showAdditionalActions,
    resolveAttributesModalRef,
    toggleStatus,
    openSnoozeModal,
    attemptStatusChange,
    handleResolveWithAttributes,
    prepareResolutionRequest,
  };
}
