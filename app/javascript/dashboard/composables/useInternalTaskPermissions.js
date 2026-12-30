import { useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { getCurrentAccount } from 'dashboard/helper/permissionsHelper';

export function useInternalTaskPermissions() {
  const user = useMapGetter('getCurrentUser');
  const teams = useMapGetter('teams/getMyTeams');
  const { accountId } = useAccount();
  // Tasks returned by the API have already passed conversation visibility.
  const canEdit = task => {
    const role = getCurrentAccount(user.value, accountId.value)?.role;
    if (role === 'administrator') return true;
    if (role !== 'agent') return false;
    return (
      task.createdBy?.id === user.value.id ||
      task.assignedToId === user.value.id ||
      (!task.assignedToId && teams.value.some(team => team.id === task.teamId))
    );
  };
  const canComplete = task => {
    const role = getCurrentAccount(user.value, accountId.value)?.role;
    return (
      canEdit(task) ||
      (['administrator', 'agent'].includes(role) &&
        !task.assignedToId &&
        !task.teamId &&
        !['completed', 'cancelled'].includes(task.status))
    );
  };
  return { canEdit, canComplete };
}
