export const NOTIFICATION_TYPES_MAPPING = {
  INTERNAL_TASK_DUE: ['i-lucide-list-checks', 'text-n-slate-11'],
  WHATSAPP_WINDOW_CLOSING: ['i-lucide-clock', 'text-n-amber-11'],
  CONVERSATION_UNANSWERED: ['i-lucide-message-square-plus', 'text-n-amber-11'],
  OPPORTUNITY_STALE: ['i-lucide-square-kanban', 'text-n-amber-11'],
  CONVERSATION_MENTION: ['i-lucide-at-sign', 'text-n-blue-11'],
  CONVERSATION_ASSIGNMENT: ['i-lucide-chevrons-right', 'text-n-blue-11'],
  CONVERSATION_CREATION: ['i-lucide-mail-plus', 'text-n-blue-11'],
  PARTICIPATING_CONVERSATION_NEW_MESSAGE: [
    'i-lucide-message-square-plus',
    'text-n-blue-11',
  ],
  ASSIGNED_CONVERSATION_NEW_MESSAGE: [
    'i-lucide-message-square-plus',
    'text-n-blue-11',
  ],
  SLA_MISSED_FIRST_RESPONSE: ['i-lucide-heart-crack', 'text-n-ruby-11'],
  SLA_MISSED_NEXT_RESPONSE: ['i-lucide-heart-crack', 'text-n-ruby-11'],
  SLA_MISSED_RESOLUTION: ['i-lucide-heart-crack', 'text-n-ruby-11'],
};

export const STALE_SALE_NOTIFICATION = 'opportunity_stale';

// A sale without conversation is its own primary actor and opens in Sales.
export const getNotificationRoute = ({
  primaryActorType,
  primaryActorId,
  conversationId,
  inboxId,
}) =>
  primaryActorType === 'Opportunity'
    ? {
        name: 'sales_dashboard_index',
        query: { opportunity: primaryActorId },
      }
    : {
        name: 'inbox_view_conversation',
        params: { inboxId, type: 'conversation', id: conversationId },
      };
