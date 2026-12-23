import { ref } from 'vue';
import {
  useChannelLineIcon,
  useChannelIcon,
  channelBadgeClass,
} from '../provider';

describe('useChannelIcon', () => {
  it('returns correct icon for API channel', () => {
    const inbox = { channel_type: 'Channel::Api' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-api');
  });

  it('returns correct icon for Facebook channel', () => {
    const inbox = { channel_type: 'Channel::FacebookPage' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-messenger');
  });

  it('returns correct icon for WhatsApp channel', () => {
    const inbox = { channel_type: 'Channel::Whatsapp' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-whatsapp');
  });

  it('returns the voice-call glyph for a voice-enabled Twilio channel', () => {
    const inbox = {
      channel_type: 'Channel::TwilioSms',
      voice_enabled: true,
    };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-voice-call');
  });

  it('returns the WhatsApp voice glyph for a voice-enabled WhatsApp channel', () => {
    const inbox = {
      channel_type: 'Channel::Whatsapp',
      voice_enabled: true,
    };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-whatsapp-voice');
  });

  it('returns the WhatsApp voice glyph for a voice-enabled Twilio WhatsApp channel', () => {
    const inbox = {
      channel_type: 'Channel::TwilioSms',
      medium: 'whatsapp',
      voice_enabled: true,
    };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-whatsapp-voice');
  });

  it('returns correct icon for Line channel', () => {
    const inbox = { channel_type: 'Channel::Line' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-line');
  });

  it('returns correct icon for SMS channel', () => {
    const inbox = { channel_type: 'Channel::Sms' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-sms');
  });

  it('returns correct icon for Telegram channel', () => {
    const inbox = { channel_type: 'Channel::Telegram' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-telegram');
  });

  it('returns correct icon for Twitter channel', () => {
    const inbox = { channel_type: 'Channel::TwitterProfile' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-x');
  });

  it('returns correct icon for WebWidget channel', () => {
    const inbox = { channel_type: 'Channel::WebWidget' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-website');
  });

  it('returns correct icon for Instagram channel', () => {
    const inbox = { channel_type: 'Channel::Instagram' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-instagram');
  });

  it('returns correct icon for TikTok channel', () => {
    const inbox = { channel_type: 'Channel::Tiktok' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-woot-tiktok');
  });

  describe('TwilioSms channel', () => {
    it('returns chat icon for regular Twilio SMS channel', () => {
      const inbox = { channel_type: 'Channel::TwilioSms' };
      const { value: icon } = useChannelIcon(inbox);
      expect(icon).toBe('i-woot-sms');
    });

    it('returns WhatsApp icon for Twilio SMS with WhatsApp medium', () => {
      const inbox = {
        channel_type: 'Channel::TwilioSms',
        medium: 'whatsapp',
      };
      const { value: icon } = useChannelIcon(inbox);
      expect(icon).toBe('i-woot-whatsapp');
    });

    it('returns chat icon for Twilio SMS with non-WhatsApp medium', () => {
      const inbox = {
        channel_type: 'Channel::TwilioSms',
        medium: 'sms',
      };
      const { value: icon } = useChannelIcon(inbox);
      expect(icon).toBe('i-woot-sms');
    });

    it('returns chat icon for Twilio SMS with undefined medium', () => {
      const inbox = {
        channel_type: 'Channel::TwilioSms',
        medium: undefined,
      };
      const { value: icon } = useChannelIcon(inbox);
      expect(icon).toBe('i-woot-sms');
    });
  });

  describe('Email channel', () => {
    it('returns mail icon for generic email channel', () => {
      const inbox = { channel_type: 'Channel::Email' };
      const { value: icon } = useChannelIcon(inbox);
      expect(icon).toBe('i-woot-mail');
    });

    it('returns Microsoft icon for Microsoft email provider', () => {
      const inbox = {
        channel_type: 'Channel::Email',
        provider: 'microsoft',
      };
      const { value: icon } = useChannelIcon(inbox);
      expect(icon).toBe('i-woot-outlook');
    });

    it('returns Google icon for Google email provider', () => {
      const inbox = {
        channel_type: 'Channel::Email',
        provider: 'google',
      };
      const { value: icon } = useChannelIcon(inbox);
      expect(icon).toBe('i-woot-gmail');
    });
  });

  it('returns default icon for unknown channel type', () => {
    const inbox = { channel_type: 'Channel::Unknown' };
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-ri-global-fill');
  });

  it('returns default icon when channel type is undefined', () => {
    const inbox = {};
    const { value: icon } = useChannelIcon(inbox);
    expect(icon).toBe('i-ri-global-fill');
  });
});

describe('colored channel outlines', () => {
  it.each([
    ['Channel::Whatsapp', 'i-ri-whatsapp-line'],
    ['Channel::Instagram', 'i-ri-instagram-line'],
    ['Channel::FacebookPage', 'i-ri-messenger-line'],
    ['Channel::Telegram', 'i-ri-telegram-line'],
    ['Channel::Tiktok', 'i-ri-tiktok-line'],
    ['Channel::Line', 'i-ri-line-line'],
    ['Channel::Sms', 'i-woot-sms'],
    ['Channel::Api', 'i-woot-api'],
    ['Channel::WebWidget', 'i-woot-website'],
  ])('resolves %s', (channel_type, icon) =>
    expect(useChannelLineIcon({ channel_type }).value.icon).toBe(icon)
  );
  it('reacts to the email provider', () => {
    const inbox = ref({ channel_type: 'Channel::Email', provider: 'google' });
    const appearance = useChannelLineIcon(inbox);
    expect(appearance.value.icon).toBe('i-woot-gmail');
    inbox.value.provider = 'microsoft';
    expect(appearance.value.icon).toBe('i-woot-outlook');
    inbox.value.provider = 'other';
    expect(appearance.value.icon).toBe('i-woot-mail');
  });
  it('colours generic email blue, apart from Outlook, in both modes', () => {
    const generic = useChannelLineIcon({
      channel_type: 'Channel::Email',
    }).value;
    expect(generic.color).toBe(
      'text-crm-channel-email dark:text-crm-channel-email-dark'
    );
    const outlook = useChannelLineIcon({
      channel_type: 'Channel::Email',
      provider: 'microsoft',
    }).value;
    expect(outlook.color).toContain('crm-channel-outlook');
  });
  it('keeps Twilio WhatsApp and voice badges', () => {
    const inbox = ref({
      channel_type: 'Channel::TwilioSms',
      medium: 'whatsapp',
    });
    const appearance = useChannelLineIcon(inbox);
    expect(appearance.value.icon).toBe('i-ri-whatsapp-line');
    inbox.value.voice_enabled = true;
    expect(appearance.value.icon).toBe('i-woot-whatsapp-voice');
  });
});

describe('channelBadgeClass', () => {
  it('uses the crm-channel token pair for brand channels', () => {
    expect(channelBadgeClass({ channel_type: 'Channel::Whatsapp' })).toBe(
      'bg-crm-channel-whatsapp dark:bg-crm-channel-whatsapp-dark'
    );
    expect(
      channelBadgeClass({ channel_type: 'Channel::Email', provider: 'google' })
    ).toBe('bg-crm-channel-gmail dark:bg-crm-channel-gmail-dark');
    expect(
      channelBadgeClass({
        channel_type: 'Channel::TwilioSms',
        medium: 'whatsapp',
      })
    ).toBe('bg-crm-channel-whatsapp dark:bg-crm-channel-whatsapp-dark');
  });

  it('falls back to a neutral ink for other channels', () => {
    expect(channelBadgeClass({ channel_type: 'Channel::Api' })).toBe(
      'bg-n-ink-3'
    );
    expect(channelBadgeClass({ channel_type: 'Channel::Email' })).toBe(
      'bg-crm-channel-email dark:bg-crm-channel-email-dark'
    );
  });
});
