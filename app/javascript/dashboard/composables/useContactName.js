import { useI18n } from 'vue-i18n';
import { getContactDisplayName } from 'shared/helpers/contactName';

export const useContactName = () => {
  const { t } = useI18n();
  const contactDisplayName = contact =>
    getContactDisplayName(contact, {
      fallbackLabel:
        contact.id == null
          ? t('CONTACT_PANEL.NOT_AVAILABLE')
          : t('FILTER.CONTACT_FALLBACK', { id: contact.id }),
    });

  return { contactDisplayName };
};
