export const roleContactVisibility = (permissions = []) => {
  if (
    permissions.includes('contact_manage') ||
    permissions.includes('contact_view_all')
  )
    return 'all';
  return permissions.includes('contact_view_inbox') ? 'inbox' : 'none';
};
export const roleContactExport = (permissions = []) =>
  roleContactVisibility(permissions) !== 'none' &&
  (permissions.includes('contact_manage') ||
    permissions.includes('contact_export'));
