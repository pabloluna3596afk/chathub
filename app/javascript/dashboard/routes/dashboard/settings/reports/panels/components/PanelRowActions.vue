<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';

const props = defineProps({
  panel: { type: Object, required: true },
  canEdit: { type: Boolean, default: false },
});
const emit = defineEmits(['open', 'edit', 'favorite', 'delete']);
const { t } = useI18n();
const items = computed(() => [
  {
    action: 'open',
    label: t('REPORT_PANELS.OPEN'),
    icon: 'i-lucide-arrow-right',
  },
  ...(props.canEdit
    ? [
        {
          action: 'edit',
          label: t('REPORT_PANELS.EDIT'),
          icon: 'i-lucide-pencil',
        },
        {
          action: 'favorite',
          label: t('REPORT_PANELS.FAVORITE'),
          icon: 'i-lucide-star',
          isSelected: props.panel.favorite,
        },
        {
          action: 'delete',
          label: t('PANEL_WORKSPACE.DELETE_PANEL'),
          icon: 'i-lucide-trash',
        },
      ]
    : []),
]);
const handleAction = ({ action }) => {
  if (action === 'open') emit('open');
  if (!props.canEdit) return;
  if (action === 'edit') emit('edit');
  if (action === 'favorite') emit('favorite');
  if (action === 'delete') emit('delete');
};
</script>

<template>
  <div @click.stop @keydown.stop>
    <MenuPopover
      :menu-items="items"
      :label="t('PANEL_WORKSPACE.ACTIONS_FOR', { name: panel.name })"
      chat-menu
      @action="handleAction"
    >
      <template #trigger="{ open, toggle }">
        <Button
          intent="tertiary"
          size="sm"
          class="size-11 min-h-11 min-w-11 md:size-8 md:min-h-8 md:min-w-8"
          icon="i-lucide-ellipsis"
          :aria-label="t('PANEL_WORKSPACE.ACTIONS_FOR', { name: panel.name })"
          :aria-expanded="open"
          @click="toggle"
        />
      </template>
    </MenuPopover>
  </div>
</template>
