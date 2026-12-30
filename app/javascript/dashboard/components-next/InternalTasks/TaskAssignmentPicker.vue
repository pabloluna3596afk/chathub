<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import Button from 'next/button/Button.vue';
import Avatar from 'next/avatar/Avatar.vue';
import TeamIcon from 'next/TeamIcon.vue';

const props = defineProps({
  modelValue: {
    type: Object,
    default: () => ({ assignedToId: null, teamId: null }),
  },
  agents: { type: Array, default: () => [] },
  teams: { type: Array, default: () => [] },
  label: { type: String, default: '' },
  field: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
});
const emit = defineEmits(['update:modelValue']);
const { t } = useI18n();
const currentUser = useMapGetter('getCurrentUser');
const ASSIGNMENT_MAX_HEIGHT = 384;
const selected = computed(
  () =>
    props.agents.find(agent => agent.id === props.modelValue.assignedToId) ||
    props.teams.find(team => team.id === props.modelValue.teamId)
);
const label = computed(
  () => props.label || selected.value?.name || t('INTERNAL_TASKS.ASSIGNER.NONE')
);
const personItem = person => ({
  action: 'person',
  value: person.id,
  label: person.name,
  title: person.name,
  thumbnail: { name: person.name, src: person.thumbnail },
  isSelected: props.modelValue.assignedToId === person.id,
});
const sectionTitleClass = 'm-0 px-2 py-2 text-xs font-medium text-n-slate-11';
const sections = computed(() =>
  [
    ...(props.agents.some(agent => agent.id === currentUser.value.id)
      ? [
          {
            items: [
              {
                ...personItem(currentUser.value),
                label: t('INTERNAL_TASKS.ASSIGNER.ME'),
              },
            ],
          },
        ]
      : []),
    {
      title: t('INTERNAL_TASKS.ASSIGNER.PEOPLE'),
      titleClass: sectionTitleClass,
      items: props.agents
        .filter(person => person.id !== currentUser.value.id)
        .map(personItem),
    },
    {
      title: t('INTERNAL_TASKS.ASSIGNER.TEAMS'),
      titleClass: sectionTitleClass,
      items: props.teams.map(team => ({
        action: 'team',
        value: team.id,
        label: team.name,
        title: team.name,
        team,
        isSelected: props.modelValue.teamId === team.id,
      })),
    },
    {
      items: [
        {
          action: 'none',
          label: t('INTERNAL_TASKS.ASSIGNER.NONE'),
          icon: 'i-lucide-minus',
          isSelected:
            !props.modelValue.assignedToId && !props.modelValue.teamId,
        },
      ],
    },
  ].filter(section => section.items.length)
);
const select = item =>
  emit('update:modelValue', {
    assignedToId: item.action === 'person' ? item.value : null,
    teamId: item.action === 'team' ? item.value : null,
  });
</script>

<template>
  <MenuPopover
    chat-menu
    show-search
    tall-search
    show-section-dividers
    :max-height="ASSIGNMENT_MAX_HEIGHT"
    :menu-sections="sections"
    :search-placeholder="t('INTERNAL_TASKS.ASSIGNER.SEARCH')"
    :label="t('INTERNAL_TASKS.EDITOR.ASSIGNEE')"
    align="start"
    panel-class="!w-64 !min-w-0 !max-w-[min(16rem,calc(100vw-2rem))] [&_button]:!min-h-0 [&_button]:!h-[1.625rem] [&_[data-overlay-scroll-content]>div]:pe-1.5 [&_button>span]:truncate"
    @action="select"
  >
    <template #search-icon>
      <span
        class="i-lucide-search pointer-events-none absolute start-3 top-1/2 size-3.5 -translate-y-1/2 text-n-slate-11"
        aria-hidden="true"
      />
    </template>
    <template #trigger="{ toggle, open }">
      <slot name="trigger" :toggle="toggle" :open="open">
        <Button
          type="button"
          :intent="field ? 'secondary' : 'tertiary'"
          :disabled="disabled"
          :class="field ? 'w-full justify-between !px-3' : ''"
          :aria-label="t('INTERNAL_TASKS.EDITOR.ASSIGNEE')"
          @click="toggle"
        >
          <Avatar
            v-if="selected && modelValue.assignedToId && !props.label"
            :name="selected.name"
            :src="selected.thumbnail"
            :size="20"
            rounded-full
          />
          <TeamIcon
            v-else-if="selected && modelValue.teamId && !props.label"
            :team="selected"
          />
          <span class="min-w-0 flex-1 truncate text-start">{{ label }}</span>
          <span
            class="i-lucide-chevron-down size-3 shrink-0 text-n-slate-11"
            aria-hidden="true"
          />
        </Button>
      </slot>
    </template>
    <template #trailing-icon="{ item }">
      <span
        v-if="item.isSelected"
        class="i-lucide-check ms-auto size-[0.9375rem]"
        aria-hidden="true"
      />
    </template>
    <template v-if="modelValue.teamId" #footer>
      <p class="m-0 px-2.5 py-2 text-xs text-n-slate-11">
        {{ t('INTERNAL_TASKS.ASSIGNER.TEAM_HINT') }}
      </p>
    </template>
  </MenuPopover>
</template>
