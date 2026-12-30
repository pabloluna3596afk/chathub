import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import { TASK_UNDO_DURATION } from 'dashboard/helper/internalTaskUi';

export function useInternalTaskActions(taskRef, conversationIdRef, onUpdated) {
  const { t } = useI18n();
  const store = useStore();
  const uiFlags = useMapGetter('internalTasks/getUIFlags');

  const isTerminal = computed(() => {
    const task = taskRef.value;
    return task && ['completed', 'cancelled'].includes(task.status);
  });

  const primaryAction = computed(() => {
    const task = taskRef.value;
    if (!task || isTerminal.value) return null;
    if (!task.assignedToId) {
      return {
        key: 'claimTask',
        label: t('INTERNAL_TASKS.ACTIONS.ASSIGN_TO_ME'),
        color: 'blue',
      };
    }
    if (task.status === 'pending') {
      return {
        key: 'startTask',
        label: t('INTERNAL_TASKS.ACTIONS.START'),
        color: 'blue',
      };
    }
    if (['in_progress', 'blocked', 'waiting_external'].includes(task.status)) {
      return {
        key: 'completeTask',
        label: t('INTERNAL_TASKS.ACTIONS.COMPLETE'),
        color: 'teal',
      };
    }
    return null;
  });

  const runAction = async action => {
    const task = taskRef.value;
    if (!task || uiFlags.value.isUpdating) return null;
    const conversationId =
      conversationIdRef?.value ?? task.conversation?.id ?? task.conversationId;
    try {
      if (
        !task.assignedToId &&
        ['startTask', 'completeTask'].includes(action)
      ) {
        await store.dispatch('internalTasks/claimTask', {
          taskId: task.id,
          conversationId,
        });
      }
      const response = await store.dispatch(
        `internalTasks/${action === 'reopenTask' ? 'updateTask' : action}`,
        {
          taskId: task.id,
          conversationId,
          ...(action === 'reopenTask'
            ? { payload: { status: 'pending' } }
            : {}),
        }
      );
      if (action === 'reopenTask') {
        useAlert(t('INTERNAL_TASKS.EDITOR.REOPENED'), {
          type: 'callback',
          message: t('INTERNAL_TASKS.EDITOR.UNDO'),
          duration: TASK_UNDO_DURATION,
          onClick: () => runAction('completeTask'),
        });
      }
      if (action === 'completeTask') {
        const completion = response.events
          ?.filter(event => event.event_type === 'completed')
          .at(-1);
        useAlert(
          t('INTERNAL_TASKS.EDITOR.COMPLETED'),
          completion
            ? {
                type: 'callback',
                message: t('INTERNAL_TASKS.EDITOR.UNDO'),
                duration: TASK_UNDO_DURATION,
                onClick: async () => {
                  try {
                    await store.dispatch('internalTasks/undoTask', {
                      taskId: task.id,
                      conversationId,
                      completionEventId: completion.id,
                    });
                    onUpdated?.();
                  } catch (error) {
                    useAlert(
                      error.response?.data?.error ||
                        t('INTERNAL_TASKS.ERRORS.STALE')
                    );
                  }
                },
              }
            : null
        );
      }
      onUpdated?.();
      return response;
    } catch (error) {
      if (action === 'claimTask' && error?.response?.status === 409) {
        useAlert(t('INTERNAL_TASKS.ERRORS.ALREADY_CLAIMED'));
        onUpdated?.();
        return null;
      }
      useAlert(
        error.response?.data?.message || t('INTERNAL_TASKS.ERRORS.SAVE')
      );
      return null;
    }
  };

  const changeStatus = async status => {
    const task = taskRef.value;
    if (!task || uiFlags.value.isUpdating || task.status === status)
      return null;
    const previousStatus = task.status;
    const conversationId =
      conversationIdRef?.value ?? task.conversation?.id ?? task.conversationId;
    try {
      const response = await store.dispatch('internalTasks/updateTask', {
        taskId: task.id,
        conversationId,
        payload: { status },
        optimisticData: { status },
      });
      const completion = response.events
        ?.filter(event => event.event_type === 'completed')
        .at(-1);
      useAlert(t('INTERNAL_TASKS.EDITOR.STATUS_UPDATED'), {
        type: 'callback',
        message: t('INTERNAL_TASKS.EDITOR.UNDO'),
        duration: TASK_UNDO_DURATION,
        onClick: async () => {
          try {
            if (status !== 'completed') {
              const { data: current } = await InternalTasksAPI.get(task.id);
              const lastStatusEvent = record =>
                record.events
                  .filter(event =>
                    ['status_changed', 'completed', 'cancelled'].includes(
                      event.event_type
                    )
                  )
                  .at(-1)?.id;
              if (lastStatusEvent(current) !== lastStatusEvent(response)) {
                useAlert(t('INTERNAL_TASKS.ERRORS.STALE'));
                return;
              }
            }
            await store.dispatch(
              status === 'completed'
                ? 'internalTasks/undoTask'
                : 'internalTasks/updateTask',
              {
                taskId: task.id,
                conversationId,
                ...(status === 'completed'
                  ? { completionEventId: completion.id }
                  : {
                      payload: { status: previousStatus },
                      optimisticData: { status: previousStatus },
                    }),
              }
            );
            onUpdated?.();
          } catch (error) {
            useAlert(
              error.response?.data?.message || t('INTERNAL_TASKS.ERRORS.STALE')
            );
          }
        },
      });
      onUpdated?.();
      return response;
    } catch (error) {
      useAlert(
        error.response?.data?.message || t('INTERNAL_TASKS.ERRORS.SAVE')
      );
      return null;
    }
  };

  return { uiFlags, isTerminal, primaryAction, runAction, changeStatus };
}
