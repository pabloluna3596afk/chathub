import { VTooltip } from 'floating-vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from './chatActionTooltip';

const CONVERSATION_SCOPE = '[data-conversation-tooltips]';

const isInConversation = (element, instance) => {
  if (element.closest(CONVERSATION_SCOPE)) return true;

  // Teleported controls keep their Vue parents, but leave the conversation DOM.
  for (let parent = instance; parent; parent = parent.$parent) {
    if (parent.$el?.nodeType === 1 && parent.$el.closest(CONVERSATION_SCOPE)) {
      return true;
    }
  }
  return false;
};

const withConversationStyle = (element, binding) => {
  if (
    !binding.value ||
    !isInConversation(element, binding.instance) ||
    !['string', 'object'].includes(typeof binding.value)
  ) {
    return binding;
  }

  const options =
    typeof binding.value === 'string'
      ? { content: binding.value }
      : binding.value;

  return {
    ...binding,
    value: {
      ...options,
      popperClass: [options.popperClass, CHAT_ACTION_TOOLTIP_CLASS],
    },
  };
};

export default {
  ...VTooltip,
  mounted(element, binding) {
    const styledBinding = withConversationStyle(element, binding);
    if (styledBinding !== binding) VTooltip.updated(element, styledBinding);
  },
  updated(element, binding) {
    VTooltip.updated(element, withConversationStyle(element, binding));
  },
};
