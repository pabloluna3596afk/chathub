const totalMessageHeight = (total, element) => {
  return total + element.scrollHeight;
};

export const getUnreadScrollTop = (panel, messageId) => {
  const unreadMessage = panel.querySelector(`[data-message-id="${messageId}"]`);
  if (!unreadMessage) return undefined;

  return (
    panel.scrollTop +
    unreadMessage.getBoundingClientRect().top -
    panel.getBoundingClientRect().top -
    panel.clientHeight / 2
  );
};

export const calculateScrollTop = (
  conversationPanelHeight,
  parentHeight,
  relevantMessages
) => {
  // add up scrollHeight of a `relevantMessages`
  let combinedMessageScrollHeight = [...relevantMessages].reduce(
    totalMessageHeight,
    0
  );
  return (
    conversationPanelHeight - combinedMessageScrollHeight - parentHeight / 2
  );
};
