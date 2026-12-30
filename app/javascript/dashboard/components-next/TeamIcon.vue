<script setup>
import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import EmojiIcon from 'next/emoji-icon-picker/EmojiIcon.vue';

const props = defineProps({ team: { type: Object, required: true } });
const teams = useMapGetter('teams/getTeams');
const saved = computed(
  () => teams.value?.find(team => team.id === props.team.id) || props.team
);
</script>

<template>
  <EmojiIcon
    v-if="saved.icon"
    :value="saved.icon"
    :color="saved.icon_color || saved.iconColor"
    class="size-4 shrink-0"
    aria-hidden="true"
  />
  <span
    v-else
    class="i-lucide-users size-4 shrink-0 text-n-slate-11"
    aria-hidden="true"
  />
</template>
