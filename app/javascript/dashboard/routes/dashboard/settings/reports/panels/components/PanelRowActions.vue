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
const sections = computed(() => [
  {
    items: [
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
          ]
        : []),
    ],
  },
  ...(props.canEdit
    ? [
        {
          items: [
            {
              action: 'delete',
              label: t('PANEL_WORKSPACE.DELETE_PANEL'),
              icon: 'i-lucide-trash-2',
            },
          ],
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
      :menu-sections="sections"
      section-dividers
      :label="t('PANEL_WORKSPACE.ACTIONS_FOR', { name: panel.name })"
      chat-menu
      @action="handleAction"
    >
      <template #trigger="{ open, toggle }">
        <Button
          intent="tertiary"
          size="xs"
          icon="i-lucide-ellipsis"
          :aria-label="t('PANEL_WORKSPACE.ACTIONS_FOR', { name: panel.name })"
          :aria-expanded="open"
          @click="toggle"
        />
      </template>
    </MenuPopover>
  </div>
</template>
