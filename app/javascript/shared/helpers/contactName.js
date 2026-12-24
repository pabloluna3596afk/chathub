import { parsePhoneNumberFromString } from 'libphonenumber-js';

const visibleName = name =>
  (name || '').replace(/\p{Default_Ignorable_Code_Point}/gu, '').trim();

export const hasUsableContactName = name =>
  /[\p{L}\p{N}]/u.test(visibleName(name));

// Phone and email share record visibility; the API has no field permission flags.
export const getContactDisplayName = (
  contact,
  { fallbackLabel = `#${contact.id}` } = {}
) => {
  if (hasUsableContactName(contact.name)) return contact.name;
  const phone = contact.phone_number || contact.phoneNumber;
  if (phone) {
    return parsePhoneNumberFromString(phone)?.formatInternational() || phone;
  }
  if (contact.email) return contact.email;

  const attributes =
    contact.additional_attributes || contact.additionalAttributes;
  const profiles = attributes?.social_profiles || attributes?.socialProfiles;
  const socialNames = [
    attributes?.social_telegram_user_name || attributes?.socialTelegramUserName,
    attributes?.social_whatsapp_user_name || attributes?.socialWhatsappUserName,
    ...Object.values(profiles || {}),
  ];
  return socialNames.find(value => value?.trim()) || fallbackLabel;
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
