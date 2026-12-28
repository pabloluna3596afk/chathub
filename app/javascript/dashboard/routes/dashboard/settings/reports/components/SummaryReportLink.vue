<script setup>
import { computed } from 'vue';
import Avatar from 'next/avatar/Avatar.vue';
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
    class="ui-link inline-flex min-w-0 items-center gap-2"
  >
    <Avatar
      v-if="row.original.type === 'agent'"
      :name="row.original.name"
      :src="row.original.thumbnail"
      :size="20"
      rounded-full
    />
    <span class="truncate">{{ row.original.name }}</span>
  </router-link>
</template>
