import { parsePhoneNumberFromString } from 'libphonenumber-js';

const visibleName = name =>
  (name || '').replace(/\p{Default_Ignorable_Code_Point}/gu, '').trim();

export const hasUsableContactName = name =>
  /[\p{L}\p{N}]/u.test(visibleName(name));

export const getContactDisplayName = (
  contact,
  {
    fallbackLabel = `#${contact.id}`,
    phoneVisible = true,
    emailVisible = true,
  } = {}
) => {
  const phone = contact.phone_number || contact.phoneNumber;
  const name = (contact.name || '').trim();
  const privatePhoneName =
    !phoneVisible &&
    phone &&
    /^[+\d\s().-]+$/u.test(name) &&
    name.replace(/\D/gu, '') === phone.replace(/\D/gu, '');
  const privateEmailName =
    !emailVisible &&
    contact.email &&
    name.toLowerCase() === contact.email.toLowerCase();
  if (hasUsableContactName(name) && !privatePhoneName && !privateEmailName) {
    return contact.name;
  }

  if (phoneVisible && phone) {
    return parsePhoneNumberFromString(phone)?.formatInternational() || phone;
  }
  if (emailVisible && contact.email) return contact.email;

  const attributes =
    contact.additional_attributes || contact.additionalAttributes;
  const profiles = attributes?.social_profiles || attributes?.socialProfiles;
  const socialNames = [
    [
      'telegram',
      attributes?.social_telegram_user_name ||
        attributes?.socialTelegramUserName,
    ],
    [
      'whatsapp',
      attributes?.social_whatsapp_user_name ||
        attributes?.socialWhatsappUserName,
    ],
    ...Object.entries(profiles || {}),
  ];
  const socialName = socialNames.find(
    ([network, value]) =>
      value?.trim() &&
      (phoneVisible ||
        (network !== 'whatsapp' && !/^[+\d\s().-]+$/u.test(value))) &&
      (emailVisible || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/u.test(value))
  );
  return socialName?.[1] || fallbackLabel;
};

export const getContactNameDecoration = name => {
  if (hasUsableContactName(name)) return '';
  const visible = visibleName(name);
  return /[^.\s]/u.test(visible) ? name.trim() : '';
};

export const getContactAvatarEmoji = name => {
  if (/\p{L}/u.test(visibleName(name))) return '';
  const segments = new Intl.Segmenter(undefined, { granularity: 'grapheme' });
  return (
    [...segments.segment(name || '')].find(({ segment }) =>
      /\p{Extended_Pictographic}|\p{Emoji_Presentation}|\u20e3/u.test(segment)
    )?.segment || ''
  );
};
