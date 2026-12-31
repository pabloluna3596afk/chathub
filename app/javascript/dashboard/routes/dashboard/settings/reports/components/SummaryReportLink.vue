<script setup>
import { computed } from 'vue';
import Avatar from 'next/avatar/Avatar.vue';
import TeamIcon from 'next/TeamIcon.vue';
const props = defineProps({
  row: {
    type: Object,
    required: true,
  },
});

const routeName = computed(() => `${props.row.original.type}_reports_show`);
</script>

<template>
  <router-link
    :to="{
      name: routeName,
      params: { id: row.original.id },
      query: $route.query,
    }"
    class="ui-link inline-flex min-w-0 max-w-full items-center gap-2"
  >
    <Avatar
      v-if="row.original.type === 'agent'"
      :name="row.original.name"
      :src="row.original.thumbnail"
      :size="20"
      rounded-full
    />
    <TeamIcon v-else-if="row.original.type === 'team'" :team="row.original" />
    <span class="truncate">{{ row.original.name }}</span>
  </router-link>
</template>
