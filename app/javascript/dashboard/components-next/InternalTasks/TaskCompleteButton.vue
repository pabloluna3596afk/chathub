<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useInternalTaskActions } from 'dashboard/composables/useInternalTaskActions';
import { useInternalTaskPermissions } from 'dashboard/composables/useInternalTaskPermissions';

const props = defineProps({
  task: { type: Object, required: true },
  conversationId: { type: [String, Number], default: null },
});
const emit = defineEmits(['updated']);
const { t } = useI18n();
const { canComplete } = useInternalTaskPermissions();
const { uiFlags, runAction } = useInternalTaskActions(
  computed(() => props.task),
  computed(() => props.conversationId || props.task.conversation?.id),
  () => emit('updated')
);
const complete = async () => {
  if (props.task.status === 'cancelled' || !canComplete(props.task)) return;
  const reopening = props.task.status === 'completed';
  await runAction(reopening ? 'reopenTask' : 'completeTask');
};
</script>

<template>
  <button
    type="button"
    class="relative flex size-5 shrink-0 items-center justify-center rounded-full border border-solid p-0 before:absolute before:-inset-2 before:content-[''] focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
    :class="
      task.status === 'completed'
        ? 'border-n-teal-9 bg-n-teal-9 text-white'
        : 'border-n-slate-8 bg-transparent text-n-slate-11 hover:bg-n-alpha-2'
    "
    :aria-label="`${t(task.status === 'completed' ? 'INTERNAL_TASKS.ACTIONS.REOPEN' : 'INTERNAL_TASKS.ACTIONS.COMPLETE')}: ${task.title}`"
    :aria-pressed="task.status === 'completed'"
    :disabled="
      uiFlags.isUpdating || task.status === 'cancelled' || !canComplete(task)
    "
    @click.stop="complete"
  >
    <span
      v-if="task.status === 'completed'"
      class="i-lucide-check size-3"
      aria-hidden="true"
    />
  </button>
</template>
