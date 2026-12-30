import { computed } from 'vue';
import { useAccount } from './useAccount';
import { usePolicy } from './usePolicy';
import { CONTACT_READ_PERMISSIONS } from 'dashboard/constants/permissions';

export function useContactPermissions() {
  const { currentAccount, isCloudFeatureEnabled } = useAccount();
  const { checkPermissions } = usePolicy();
  const visibility = computed(() => {
    if (
      checkPermissions(['administrator', 'contact_manage', 'contact_view_all'])
    )
      return 'all';
    if (checkPermissions(['agent']))
      return currentAccount.value?.settings?.agent_contact_visibility || 'all';
    return checkPermissions(['contact_view_inbox']) ? 'inbox' : 'none';
  });
  const canExportContacts = computed(
    () =>
      isCloudFeatureEnabled('customer_data_export') &&
      visibility.value !== 'none' &&
      (checkPermissions([
        'administrator',
        'contact_manage',
        'contact_export',
      ]) ||
        (checkPermissions(['agent']) &&
          currentAccount.value?.settings?.agent_contact_export === true))
  );
  return {
    visibility,
    canExportContacts,
    contactReadPermissions: CONTACT_READ_PERMISSIONS,
  };
}
