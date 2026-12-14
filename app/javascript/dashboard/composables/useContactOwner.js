import { computed } from 'vue';
import { useStore } from './store';
import { STANDARD_CONTACT_COLUMNS } from 'dashboard/helper/contactTableColumns';

export const isContactOwnerVariable = variable =>
  variable.reference?.path === 'contact.assigned_agent' ||
  variable.reference?.path?.startsWith('contact.assigned_agent.');

export const hasContactOwnerFilter = filters =>
  (filters?.payload || filters || []).some(
    filter =>
      (filter.attribute_key || filter.attributeKey) === 'assigned_agent_id'
  );

export const useContactOwner = () => {
  const store = useStore();
  const contactOwnerEnabled = computed(() => {
    const accountId = store?.state?.route?.params?.accountId;
    return (
      store?.getters?.['accounts/getAccount']?.(accountId)
        ?.contact_owner_enabled === true
    );
  });
  const contactColumns = computed(() =>
    STANDARD_CONTACT_COLUMNS.filter(
      column => contactOwnerEnabled.value || column.key !== 'assigned_agent'
    )
  );
  return { contactOwnerEnabled, contactColumns };
};
