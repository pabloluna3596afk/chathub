import {
  getContactDisplayName,
  getContactNameDecoration,
  getContactAvatarEmoji,
  hasUsableContactName,
} from '../contactName';

describe('contact name presentation', () => {
  it.each(['.', '...', '🌸', '👩🏽‍⚕️', '\u3164', '\u200b', '-'])(
    'uses a formatted phone for %s without changing the stored name',
    name => {
      const contact = Object.freeze({
        id: 8,
        name,
        phone_number: '+593987001122',
      });
      expect(getContactDisplayName(contact)).toBe('+593 98 700 1122');
      expect(contact.name).toBe(name);
      expect(hasUsableContactName(name)).toBe(false);
    }
  );

  it.each(['.', '...', '🌸', '👩🏽‍⚕️', '\u3164', '\u200b', '-'])(
    'uses a localized ID label without a phone for %s',
    name => {
      expect(
        getContactDisplayName({ id: 8, name }, { fallbackLabel: 'Contacto #8' })
      ).toBe('Contacto #8');
    }
  );

  it.each(['Ana 🌸', '李', 'محمد', '7'])(
    'preserves meaningful Unicode name %s',
    name => {
      expect(getContactDisplayName({ id: 8, name })).toBe(name);
      expect(
        getContactDisplayName({ id: 8, name, phone_number: '+593987001122' })
      ).toBe(name);
      expect(getContactNameDecoration(name)).toBe('');
    }
  );

  it('uses email before a social username and the ID label', () => {
    const contact = {
      id: 8,
      name: '.',
      email: 'ana@example.test',
      additional_attributes: { social_telegram_user_name: '@ana' },
    };
    expect(getContactDisplayName(contact)).toBe('ana@example.test');
    expect(getContactDisplayName({ ...contact, email: '' })).toBe('@ana');
  });

  it('ignores a nonbreaking-whitespace social alias just like the server', () => {
    expect(
      getContactDisplayName(
        {
          id: 8,
          name: '.',
          additional_attributes: {
            social_telegram_user_name: '\u00a0',
          },
        },
        { fallbackLabel: 'Contacto #8' }
      )
    ).toBe('Contacto #8');
  });

  it('keeps a short stored phone visible when it cannot be formatted', () => {
    expect(
      getContactDisplayName({ id: 8, name: '.', phone_number: '+1' })
    ).toBe('+1');
  });

  it.each(['.', '...', '\u3164', '\u200b', ' '])(
    'does not decorate an invisible or dotted name %s',
    name => {
      expect(getContactNameDecoration(name)).toBe('');
      expect(getContactAvatarEmoji(name)).toBe('');
    }
  );

  it.each(['🌸', '👩🏽‍⚕️', '🇪🇨'])('keeps the complete first emoji %s', name => {
    expect(getContactAvatarEmoji(name + ' 🌿')).toBe(name);
    expect(getContactNameDecoration(name)).toBe(name);
  });

  it('keeps a complete keycap avatar while preserving its meaningful numeric name', () => {
    expect(getContactAvatarEmoji('7️⃣')).toBe('7️⃣');
    expect(getContactDisplayName({ id: 8, name: '7️⃣' })).toBe('7️⃣');
    expect(getContactNameDecoration('7️⃣')).toBe('');
  });
});
