import {
  INBOX_TYPES,
  TWILIO_CHANNEL_MEDIUM,
  isVoiceCallEnabled,
  getInboxVoiceIcon,
} from 'dashboard/helper/inbox';
import { computed } from 'vue';

const channelTypeIconMap = {
  'Channel::Api': 'i-woot-api',
  'Channel::Email': 'i-woot-mail',
  'Channel::FacebookPage': 'i-woot-messenger',
  'Channel::Line': 'i-woot-line',
  'Channel::Sms': 'i-woot-sms',
  'Channel::Telegram': 'i-woot-telegram',
  'Channel::TwilioSms': 'i-woot-sms',
  'Channel::TwitterProfile': 'i-woot-x',
  'Channel::WebWidget': 'i-woot-website',
  'Channel::Whatsapp': 'i-woot-whatsapp',
  'Channel::Instagram': 'i-woot-instagram',
  'Channel::Tiktok': 'i-woot-tiktok',
};

const providerIconMap = {
  microsoft: 'i-woot-outlook',
  google: 'i-woot-gmail',
};

// Full-color brand icons. Most come from the `logos` Iconify set; Instagram,
// Outlook and Line use custom `woot` glyphs since the `logos` versions are
// monochrome or missing. Channels not listed here have no brand variant and
// callers should fall back to the monochrome glyph via useChannelIcon.
const channelTypeBrandIconMap = {
  'Channel::FacebookPage': 'i-logos-messenger',
  'Channel::Line': 'i-woot-line-color',
  'Channel::Telegram': 'i-logos-telegram',
  'Channel::Whatsapp': 'i-logos-whatsapp-icon',
  'Channel::Instagram': 'i-woot-instagram-color',
  'Channel::Tiktok': 'i-logos-tiktok-icon',
};

const providerBrandIconMap = {
  microsoft: 'i-woot-outlook-color',
  google: 'i-logos-google-gmail',
};

const resolveInbox = inbox => inbox?.value ?? inbox;

const channelTypeOf = inboxDetails =>
  inboxDetails?.channel_type || inboxDetails?.channelType;

export function useChannelIcon(inbox) {
  const channelIcon = computed(() => {
    const inboxDetails = resolveInbox(inbox);
    const type = channelTypeOf(inboxDetails);
    let icon = channelTypeIconMap[type];

    if (type === INBOX_TYPES.EMAIL && inboxDetails.provider) {
      if (Object.keys(providerIconMap).includes(inboxDetails.provider)) {
        icon = providerIconMap[inboxDetails.provider];
      }
    }

    // Special case for Twilio whatsapp
    if (
      type === INBOX_TYPES.TWILIO &&
      inboxDetails.medium === TWILIO_CHANNEL_MEDIUM.WHATSAPP
    ) {
      icon = 'i-woot-whatsapp';
    }

    // Voice-enabled inboxes use the combined channel + voice-wave badge glyph.
    if (isVoiceCallEnabled(inboxDetails)) {
      icon = getInboxVoiceIcon(type, inboxDetails.medium);
    }

    return icon ?? 'i-ri-global-fill';
  });

  return channelIcon;
}

export function useChannelBrandIcon(inbox) {
  return computed(() => {
    const inboxDetails = resolveInbox(inbox);
    const type = channelTypeOf(inboxDetails);
    let icon = channelTypeBrandIconMap[type];

    if (type === INBOX_TYPES.EMAIL && inboxDetails.provider) {
      if (Object.keys(providerBrandIconMap).includes(inboxDetails.provider)) {
        icon = providerBrandIconMap[inboxDetails.provider];
      }
    }

    if (
      type === INBOX_TYPES.TWILIO &&
      inboxDetails.medium === TWILIO_CHANNEL_MEDIUM.WHATSAPP
    ) {
      icon = channelTypeBrandIconMap['Channel::Whatsapp'];
    }

    return icon ?? null;
  });
}

const channelLineAppearance = {
  'Channel::Whatsapp': [
    'i-ri-whatsapp-line',
    'text-crm-channel-whatsapp dark:text-crm-channel-whatsapp-dark',
  ],
  'Channel::Instagram': [
    'i-ri-instagram-line',
    'text-crm-channel-instagram dark:text-crm-channel-instagram-dark',
  ],
  'Channel::FacebookPage': [
    'i-ri-messenger-line',
    'text-crm-channel-messenger dark:text-crm-channel-messenger-dark',
  ],
  'Channel::Telegram': [
    'i-ri-telegram-line',
    'text-crm-channel-telegram dark:text-crm-channel-telegram-dark',
  ],
  'Channel::Tiktok': [
    'i-ri-tiktok-line',
    'text-crm-menu-strong dark:text-crm-menu-strong-dark',
  ],
  'Channel::Email': [
    'i-woot-mail',
    'text-crm-channel-email dark:text-crm-channel-email-dark',
  ],
  'Channel::Line': [
    'i-ri-line-line',
    'text-crm-channel-line dark:text-crm-channel-line-dark',
  ],
};

const providerLineAppearance = {
  google: [
    'i-woot-gmail',
    'text-crm-channel-gmail dark:text-crm-channel-gmail-dark',
  ],
  microsoft: [
    'i-woot-outlook',
    'text-crm-channel-outlook dark:text-crm-channel-outlook-dark',
  ],
};

export function useChannelLineIcon(inbox) {
  const monochromeIcon = useChannelIcon(inbox);
  return computed(() => {
    const details = resolveInbox(inbox);
    const type = channelTypeOf(details);
    const isTwilioWhatsapp =
      type === INBOX_TYPES.TWILIO &&
      details.medium === TWILIO_CHANNEL_MEDIUM.WHATSAPP;
    const appearance =
      (type === INBOX_TYPES.EMAIL &&
        providerLineAppearance[details.provider]) ||
      channelLineAppearance[isTwilioWhatsapp ? INBOX_TYPES.WHATSAPP : type];
    return {
      icon: isVoiceCallEnabled(details)
        ? monochromeIcon.value
        : (appearance?.[0] ?? monochromeIcon.value),
      color:
        appearance?.[1] ?? 'text-crm-menu-text dark:text-crm-menu-text-dark',
    };
  });
}

// Solid channel badge colors (the glyph is drawn in white on top). Channels
// without a brand color fall back to a neutral ink.
const channelBadgeAppearance = {
  'Channel::Whatsapp':
    'bg-crm-channel-whatsapp dark:bg-crm-channel-whatsapp-dark',
  'Channel::Instagram':
    'bg-crm-channel-instagram dark:bg-crm-channel-instagram-dark',
  'Channel::FacebookPage':
    'bg-crm-channel-messenger dark:bg-crm-channel-messenger-dark',
  'Channel::Telegram':
    'bg-crm-channel-telegram dark:bg-crm-channel-telegram-dark',
  'Channel::Line': 'bg-crm-channel-line dark:bg-crm-channel-line-dark',
  'Channel::Email': 'bg-crm-channel-email dark:bg-crm-channel-email-dark',
};

const providerBadgeAppearance = {
  google: 'bg-crm-channel-gmail dark:bg-crm-channel-gmail-dark',
  microsoft: 'bg-crm-channel-outlook dark:bg-crm-channel-outlook-dark',
};

export const channelBadgeClass = inbox => {
  const details = resolveInbox(inbox);
  const type = channelTypeOf(details);
  const isTwilioWhatsapp =
    type === INBOX_TYPES.TWILIO &&
    details?.medium === TWILIO_CHANNEL_MEDIUM.WHATSAPP;
  return (
    (type === INBOX_TYPES.EMAIL &&
      providerBadgeAppearance[details?.provider]) ||
    channelBadgeAppearance[isTwilioWhatsapp ? INBOX_TYPES.WHATSAPP : type] ||
    'bg-n-ink-3'
  );
};
