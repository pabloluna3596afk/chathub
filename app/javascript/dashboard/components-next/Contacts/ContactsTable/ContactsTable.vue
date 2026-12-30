<script setup>
import { useContactName } from 'dashboard/composables/useContactName';
import ContactName from 'dashboard/components-next/Contacts/ContactName.vue';
import { useContactOwner } from 'dashboard/composables/useContactOwner';
import { computed, nextTick, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { formatAttributeValue } from 'dashboard/composables/useFeaturedAttributes';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useExactTimestamp } from 'shared/composables/useExactTimestamp';
import {
  buildCustomColumns,
  resolveVisibleColumns,
  isCustomColumnKey,
  attributeKeyFromColumn,
} from 'dashboard/helper/contactTableColumns';

import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import ContactEditDialog from 'dashboard/components-next/Contacts/ContactEditDialog.vue';
import { useMediaQuery } from '@vueuse/core';
import { ALLOWED_CONTACTS_PER_PAGE } from 'dashboard/helper/contactTableColumns';
import ConfirmContactDeleteDialog from 'dashboard/components-next/Contacts/ContactsForm/ConfirmContactDeleteDialog.vue';
import ContactTableLabels from 'dashboard/components-next/Contacts/ContactsTable/ContactTableLabels.vue';

const props = defineProps({
  contacts: { type: Array, default: () => [] },
  selectedContactIds: { type: Array, default: () => [] },
  total: { type: Number, default: 0 },
  unfilteredTotal: { type: Number, default: null },
  contextFiltered: { type: Boolean, default: false },
  searchable: { type: Boolean, default: true },
  isLoading: { type: Boolean, default: false },
  isUpdating: { type: Boolean, default: false },
});

const emit = defineEmits(['toggleContact', 'showContact', 'clear']);
const state = defineModel('state', { type: Object, required: true });
const isMobile = useMediaQuery('(max-width: 767px)');
const contactToEdit = ref(null);
const editDialogRef = ref(null);

const { contactDisplayName } = useContactName();

const { contactColumns } = useContactOwner();

const { isAdmin } = useAdmin();
const EMPTY = '';
const exactTimestamp = useExactTimestamp();

const { t, locale } = useI18n();
const { uiSettings } = useUISettings();
const getAttributesByModel = useMapGetter('attributes/getAttributesByModel');

const contactAttributeDefs = computed(() => {
  const getter = getAttributesByModel.value;
  return typeof getter === 'function' ? getter('contact_attribute') || [] : [];
});

const customColumns = computed(() =>
  buildCustomColumns(contactAttributeDefs.value)
);

const columnByKey = computed(() => {
  const map = {};
  contactColumns.value.forEach(col => {
    map[col.key] = {
      ...col,
      label: t(`CONTACTS_LAYOUT.TABLE.COLUMNS.${col.labelKey}`),
    };
  });
  customColumns.value.forEach(col => {
    map[col.key] = col;
  });
  return map;
});

const visibleColumnKeys = computed(() =>
  resolveVisibleColumns(
    uiSettings.value?.contacts_table_columns,
    Object.keys(columnByKey.value),
    customColumns.value
  )
);

const selectPageTitle = computed(() =>
  t('CONTACTS_LAYOUT.TABLE.SELECT_PAGE', { count: props.contacts.length })
);

const toggleSelectAll = shouldSelect => {
  props.contacts.forEach(contact => {
    emit('toggleContact', { id: contact.id, value: shouldSelect });
  });
};

const contactToDelete = ref(null);
const deleteDialogRef = ref(null);

const rowActions = () => [
  ...(isMobile.value
    ? [
        {
          action: 'edit',
          label: t('CONTACTS_LAYOUT.HEADER.EDIT'),
          icon: 'i-lucide-pencil',
        },
      ]
    : []),
  {
    action: 'open',
    label: t('CONTACTS_LAYOUT.CARD.OPEN'),
    icon: 'i-lucide-user',
  },
  ...(isAdmin.value
    ? [
        {
          action: 'delete',
          label: t('CONTACTS_LAYOUT.CARD.DELETE'),
          icon: 'i-lucide-trash-2',
        },
      ]
    : []),
];

const handleRowAction = async ({ row, action }) => {
  if (action === 'open') emit('showContact', row.id);
  if (action === 'edit') {
    contactToEdit.value = row;
    await nextTick();
    editDialogRef.value.open();
  }
  if (action === 'delete') {
    contactToDelete.value = { id: row.id, name: row.name };
    await nextTick();
    deleteDialogRef.value?.dialogRef.open();
  }
};

const formatTimestamp = timestamp => {
  if (!timestamp) return '';
  return dynamicTime(timestamp, locale.value);
};

const companyName = contact =>
  contact.additionalAttributes?.companyName ||
  contact.additionalAttributes?.company_name ||
  '';

const cityName = contact =>
  contact.additionalAttributes?.city || contact.location || '';

const countryName = contact =>
  contact.additionalAttributes?.country ||
  contact.additionalAttributes?.countryCode ||
  contact.countryCode ||
  '';

const assignedAgentName = contact =>
  contact.assignedAgent?.availableName || contact.assignedAgent?.name || '';

const customAttrValue = (contact, column) => {
  const attrs = contact.customAttributes || contact.custom_attributes || {};
  const key = column.attributeKey || attributeKeyFromColumn(column.key);
  const raw = attrs[key];
  const empty = raw === undefined || raw === null || raw === '';
  if (empty && column.formula) {
    return formatAttributeValue(0, column.displayType);
  }
  if (empty) return '';
  return formatAttributeValue(raw, column.displayType);
};

const cellText = (contact, column) => {
  switch (column.key) {
    case 'name':
      return contactDisplayName(contact);
    case 'document_number':
      return contact.documentNumber;
    case 'phone_number':
      return contact.phoneNumber;
    case 'email':
      return contact.email;
    case 'identifier':
      return contact.identifier;
    case 'labels':
      return (contact.labels || []).join(', ');
    case 'assigned_agent':
      return assignedAgentName(contact);
    case 'company_name':
      return companyName(contact);
    case 'city':
      return cityName(contact);
    case 'country':
      return countryName(contact);
    case 'created_at':
      return formatTimestamp(contact.createdAt);
    case 'last_activity_at':
      return formatTimestamp(contact.lastActivityAt);
    case 'blocked':
      return contact.blocked
        ? t('CONTACTS_LAYOUT.TABLE.COLUMNS.BLOCKED_YES')
        : t('CONTACTS_LAYOUT.TABLE.COLUMNS.BLOCKED_NO');
    default:
      if (isCustomColumnKey(column.key))
        return customAttrValue(contact, column);
      return '';
  }
};

const columnLayout = column => {
  if (column.key === 'name')
    return { priority: 'essential', minWidth: 12, name: true };
  if (column.key === 'phone_number')
    return {
      priority: 'essential',
      minWidth: 10,
      maxWidth: 14,
      subtitle: true,
    };
  if (column.key === 'email')
    return {
      priority: 'essential',
      minWidth: 14,
      maxWidth: 20,
      subtitle: true,
    };
  if (['company_name', 'assigned_agent', 'labels'].includes(column.key)) {
    return { priority: 'useful', minWidth: 10, maxWidth: 16, subtitle: true };
  }
  return {
    priority: 'extra',
    minWidth: 10,
    maxWidth: 16,
    subtitle: ['document_number', 'identifier', 'city', 'country'].includes(
      column.key
    ),
  };
};

const tableColumns = computed(() =>
  visibleColumnKeys.value
    .map(key => columnByKey.value[key])
    .filter(Boolean)
    .map(column => ({
      key: column.key,
      label: column.label,
      sortKey: column.sortable ? column.sortKey : undefined,
      numeric: column.numeric,
      tabular: column.key === 'phone_number',
      ...columnLayout(column),
      value: contact => cellText(contact, column),
    }))
);

const showsCompany = computed(() =>
  visibleColumnKeys.value.includes('company_name')
);
</script>

<template>
  <ListTable
    v-model:state="state"
    server-side
    :searchable="searchable"
    :total="total"
    :unfiltered-total="unfilteredTotal"
    :context-filtered="contextFiltered"
    :per-page-options="ALLOWED_CONTACTS_PER_PAGE"
    :count-label="
      count => t('CONTACTS_LAYOUT.TABLE.COUNT', count, { n: count })
    "
    :search-placeholder="t('CONTACTS_LAYOUT.HEADER.SEARCH_PLACEHOLDER')"
    fill
    clickable
    selectable
    :label="t('CONTACTS_LAYOUT.HEADER.TITLE')"
    :columns="tableColumns"
    :rows="contacts"
    :row-label="contactDisplayName"
    :selected-ids="selectedContactIds"
    :select-all-label="selectPageTitle"
    :select-label="
      contact =>
        t('GENERAL.ACCESSIBILITY.SELECT_CONTACT', { name: contact.name })
    "
    :row-actions="rowActions"
    :is-loading="isLoading"
    :is-updating="isUpdating"
    :loading-rows="15"
    @clear="emit('clear')"
    @row-click="emit('showContact', $event.id)"
    @toggle-row="emit('toggleContact', $event)"
    @toggle-all="toggleSelectAll"
    @action="handleRowAction"
  >
    <template #toolbar><slot name="toolbar" /></template>
    <template #empty><slot name="empty" /></template>
    <template #leading="{ row: contact, size }">
      <Avatar
        :name="contact.name"
        rounded-full
        :src="contact.thumbnail"
        :size="size"
        hide-offline-status
      />
    </template>
    <template #title="{ row: contact }">
      <ContactName :contact="contact" />
    </template>
    <template #title-note="{ row: contact }">
      <span
        v-if="!showsCompany && companyName(contact)"
        class="min-w-0 truncate text-xs text-n-slate-11"
      >
        {{ companyName(contact) }}
      </span>
    </template>
    <template #card-status="{ row: contact }">
      <span
        v-if="!showsCompany && companyName(contact)"
        class="min-w-0 truncate text-xs text-n-slate-11"
      >
        {{ companyName(contact) }}
      </span>
    </template>
    <template #cell-labels="{ row: contact }">
      <ContactTableLabels
        v-if="contact.labels?.length"
        :label-titles="contact.labels"
      />
    </template>
    <template #cell-assigned_agent="{ row: contact }">
      <span
        v-if="assignedAgentName(contact)"
        class="flex min-w-0 items-center gap-2"
      >
        <Avatar
          :name="assignedAgentName(contact)"
          rounded-full
          :src="contact.assignedAgent?.thumbnail"
          :size="20"
          hide-offline-status
        />
        <span class="truncate">{{ assignedAgentName(contact) }}</span>
      </span>
      <span v-else class="text-n-slate-10">{{ EMPTY }}</span>
    </template>
    <template
      v-for="(field, key) in {
        last_activity_at: 'lastActivityAt',
        created_at: 'createdAt',
      }"
      #[`cell-${key}`]="{ row: contact, column }"
      :key="key"
    >
      <span
        v-if="contact[field]"
        class="block whitespace-nowrap"
        :data-tip="exactTimestamp(contact[field])"
      >
        {{ column.value(contact) }}
      </span>
      <span v-else class="text-n-slate-10">{{ EMPTY }}</span>
    </template>
  </ListTable>
  <ContactEditDialog
    v-if="contactToEdit"
    ref="editDialogRef"
    :selected-contact="contactToEdit"
  />
  <ConfirmContactDeleteDialog
    v-if="contactToDelete"
    ref="deleteDialogRef"
    :selected-contact="contactToDelete"
    @go-to-contacts-list="
      emit('toggleContact', { id: contactToDelete.id, value: false })
    "
  />
</template>
