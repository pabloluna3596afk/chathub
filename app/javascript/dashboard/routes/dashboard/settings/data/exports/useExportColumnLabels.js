import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { STANDARD_CONTACT_COLUMNS } from 'dashboard/helper/contactTableColumns';

export const useExportColumnLabels = () => {
  const { t, te } = useI18n();
  const attributes = useMapGetter('attributes/getAttributesByModel');
  const customLabels = computed(() => {
    const contacts = attributes.value('contact_attribute');
    const conversations = Object.fromEntries(
      attributes
        .value('conversation_attribute')
        .map(item => [item.attribute_key, item.attribute_display_name])
    );
    const contactLabels = {};
    contacts.forEach(item => {
      contactLabels[item.attribute_key] = item.attribute_display_name;
      const key =
        item.attribute_key in conversations
          ? `contact_${item.attribute_key}`
          : item.attribute_key;
      conversations[key] = item.attribute_display_name;
    });
    return { contacts: contactLabels, conversations };
  });

  const labelFor = (column, type = 'conversations') => {
    if (type === 'contacts') {
      const standard = STANDARD_CONTACT_COLUMNS.find(
        item => item.exportKey === column
      );
      if (column === 'id' || standard) {
        return t(`CONTACTS_LAYOUT.TABLE.COLUMNS.${standard?.labelKey || 'ID'}`);
      }
    } else {
      const key = `DATA_EXPORTS.FIELDS.${column.replace('metrics:', '')}`;
      if (te(key)) return t(key);
    }
    return customLabels.value[type][column] || column;
  };
  return { labelFor };
};
