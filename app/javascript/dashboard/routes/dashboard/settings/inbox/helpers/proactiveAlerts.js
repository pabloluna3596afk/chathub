import { INBOX_TYPES } from 'dashboard/helper/inbox';

export const isWhatsappAlertInbox = inbox =>
  inbox.channel_type === INBOX_TYPES.WHATSAPP ||
  (inbox.channel_type === INBOX_TYPES.TWILIO && inbox.medium === 'whatsapp');

export const proactiveAlertSettings = inbox => {
  const settings = {
    enabled: false,
    unanswered_minutes: 120,
    escalate: true,
    ...inbox.proactive_alerts,
  };
  if (isWhatsappAlertInbox(inbox)) {
    settings.whatsapp_window_minutes ??= 120;
  } else {
    delete settings.whatsapp_window_minutes;
  }
  return settings;
};
