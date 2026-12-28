import { shallowRef } from 'vue';

export const resolutionRequest = shallowRef(null);

export const finishResolutionRequest = (
  resolved,
  request = resolutionRequest.value
) => {
  if (resolutionRequest.value === request) resolutionRequest.value = null;
  request?.finish(resolved);
};

export const requestConversationResolution = (
  conversationId,
  accountId,
  action = null
) => {
  finishResolutionRequest(false);
  return new Promise(finish => {
    resolutionRequest.value = { conversationId, accountId, action, finish };
  });
};
