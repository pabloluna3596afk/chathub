<script setup>
import { useRouter, useRoute } from 'vue-router';
import ContactsTable from 'dashboard/components-next/Contacts/ContactsTable/ContactsTable.vue';

defineProps({
  contacts: { type: Array, default: () => [] },
  selectedContactIds: { type: Array, default: () => [] },
  total: { type: Number, default: 0 },
  unfilteredTotal: { type: Number, default: null },
  contextFiltered: { type: Boolean, default: false },
  searchable: { type: Boolean, default: true },
  isLoading: { type: Boolean, default: false },
  isUpdating: { type: Boolean, default: false },
});
const emit = defineEmits(['toggleContact', 'clear']);
const state = defineModel('state', { type: Object, required: true });
const router = useRouter();
const route = useRoute();
const onClickViewDetails = contactId => {
  const routeTypes = {
    contacts_dashboard_segments_index: ['contacts_edit_segment', 'segmentId'],
    contacts_dashboard_labels_index: ['contacts_edit_label', 'label'],
  };
  const [name, paramKey] = routeTypes[route.name] || ['contacts_edit'];
  router.push({
    name,
    params: {
      contactId,
      ...(paramKey && { [paramKey]: route.params[paramKey] }),
    },
    query: route.query,
  });
};
</script>

<template>
  <ContactsTable
    v-model:state="state"
    :contacts="contacts"
    :selected-contact-ids="selectedContactIds"
    :total="total"
    :unfiltered-total="unfilteredTotal"
    :context-filtered="contextFiltered"
    :searchable="searchable"
    :is-loading="isLoading"
    :is-updating="isUpdating"
    @clear="emit('clear')"
    @toggle-contact="emit('toggleContact', $event)"
    @show-contact="onClickViewDetails"
  >
    <template #toolbar><slot name="toolbar" /></template>
    <template #empty><slot name="empty" /></template>
  </ContactsTable>
</template>
