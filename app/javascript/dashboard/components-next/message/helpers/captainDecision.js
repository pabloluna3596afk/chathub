export function hasCaptainDetails({ captainDecisionAvailable }) {
  return captainDecisionAvailable === true;
}

export function withoutDuplicateHandoffs(messages) {
  const hiddenIds = new Set();
  let note;
  let activityMessage;

  messages.forEach(message => {
    const attributes = message.contentAttributes || {};
    const activity = attributes.activity;
    const isHandoff =
      activity?.type === 'conversation_status_changed' &&
      activity.status === 'open' &&
      activity.previousStatus === 'pending' &&
      activity.source?.type === 'captain';

    if (activity?.type === 'conversation_status_changed' && !isHandoff) {
      note = undefined;
      activityMessage = undefined;
    }
    if (message.private && attributes.captainHandoff && !attributes.deleted) {
      note = message;
    }
    if (isHandoff) activityMessage = message;

    if (
      note &&
      activityMessage &&
      note.sender?.name ===
        activityMessage.contentAttributes.activity.source.name
    ) {
      hiddenIds.add(activityMessage.id);
      note = undefined;
      activityMessage = undefined;
    }
  });

  return messages.filter(message => !hiddenIds.has(message.id));
}
