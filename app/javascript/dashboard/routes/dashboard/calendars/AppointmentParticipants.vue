<script setup>
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
defineProps({
  event: { type: Object, required: true },
  compact: Boolean,
});
</script>

<template>
  <span class="flex min-w-0 flex-col" :class="compact ? 'gap-1' : 'gap-1.5'">
    <span
      class="flex min-w-0 items-center gap-2 text-body-main font-medium text-n-slate-12"
    >
      <slot name="leading" />
      <Avatar
        v-if="event.contact"
        :name="event.contact.name || event.contact.email || ''"
        :src="event.contact.thumbnail || ''"
        :size="compact ? 16 : 24"
        rounded-full
      />
      <span class="min-w-0 truncate">{{
        event.contact?.name || event.contact?.email || event.summary
      }}</span>
      <slot name="trailing" />
    </span>
    <span v-if="compact" class="truncate text-xs text-n-slate-11">
      {{
        [
          event.contact ? event.calendar_service_name || event.summary : '',
          event.personName || event.calendar_resource_name,
          event.calendar_place_name,
        ]
          .filter(Boolean)
          .join(' · ')
      }}<slot name="status" />
    </span>
    <template v-else>
      <span v-if="event.contact" class="truncate text-xs text-n-slate-11">{{
        event.calendar_service_name || event.summary
      }}</span>
      <span
        v-if="event.personName || event.calendar_resource_name"
        class="flex min-w-0 items-center gap-2 text-xs text-n-slate-11"
      >
        <Avatar
          :name="event.personName || event.calendar_resource_name"
          :src="event.personThumbnail || ''"
          :size="20"
          rounded-full
        />
        <span class="truncate">{{
          event.personName || event.calendar_resource_name
        }}</span>
      </span>
      <span
        v-if="event.calendar_place_name"
        class="flex min-w-0 items-center gap-2 text-xs text-n-slate-11"
        ><span
          class="i-lucide-building-2 size-3.5 shrink-0"
          aria-hidden="true"
        />{{ event.calendar_place_name }}</span
      >
    </template>
  </span>
</template>
