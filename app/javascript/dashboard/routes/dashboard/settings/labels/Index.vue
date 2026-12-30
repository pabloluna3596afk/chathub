<script setup>
import SettingsPresetLibrary from 'dashboard/components-next/preset/SettingsPresetLibrary.vue';
import { useAlert } from 'dashboard/composables';
import { computed, onBeforeMount, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { picoSearch } from '@chatwoot/pico-search';
import LabelsAPI from 'dashboard/api/labels';

import AddLabel from './AddLabel.vue';
import EditLabel from './EditLabel.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import SettingsLayout from '../SettingsLayout.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import LabelUsage from './LabelUsage.vue';
import LabelBulkDelete from './LabelBulkDelete.vue';

const getters = useStoreGetters();
const store = useStore();
const { t } = useI18n();
const { isAdmin } = useAdmin();

const loading = ref({});
const showAddPopup = ref(false);
const showEditPopup = ref(false);
const showDeleteConfirmationPopup = ref(false);
const selectedLabel = ref({});
const selectedIds = ref(new Set());
// null while loading; false when they could not be read.
const conversationCounts = ref(null);
// What the person just chose, until the server answers.
const pendingSidebar = reactive({});

const records = computed(() => getters['labels/getLabels'].value);
watch(records, labels => {
  const available = new Set(labels.map(label => label.id));
  selectedIds.value = new Set(
    [...selectedIds.value].filter(id => available.has(id))
  );
});
const toggleRow = ({ id, value }) => {
  const ids = new Set(selectedIds.value);
  if (value) ids.add(id);
  else ids.delete(id);
  selectedIds.value = ids;
};

const searchRecords = (items, query) =>
  picoSearch(items, query, [{ name: 'title', weight: 4 }, 'description']);
const uiFlags = computed(() => getters['labels/getUIFlags'].value);
const toggleAll = (value, rows) => {
  const ids = new Set(selectedIds.value);
  rows.forEach(label => {
    if (value) ids.add(label.id);
    else ids.delete(label.id);
  });
  selectedIds.value = ids;
};

const deleteMessage = computed(() => ` ${selectedLabel.value.title}?`);

const openAddPopup = () => {
  showAddPopup.value = true;
};
const hideAddPopup = () => {
  showAddPopup.value = false;
};

const openEditPopup = response => {
  showEditPopup.value = true;
  selectedLabel.value = response;
};
const hideEditPopup = () => {
  showEditPopup.value = false;
};

const openDeletePopup = response => {
  showDeleteConfirmationPopup.value = true;
  selectedLabel.value = response;
};
const closeDeletePopup = () => {
  showDeleteConfirmationPopup.value = false;
};

const deleteLabel = async id => {
  try {
    await store.dispatch('labels/delete', id);
    useAlert(t('LABEL_MGMT.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    const errorMessage =
      error?.message || t('LABEL_MGMT.DELETE.API.ERROR_MESSAGE');
    useAlert(errorMessage);
  } finally {
    loading.value[selectedLabel.value.id] = false;
  }
};

const confirmDeletion = () => {
  loading.value[selectedLabel.value.id] = true;
  closeDeletePopup();
  deleteLabel(selectedLabel.value.id);
};

const getLabelMenuItems = label => [
  {
    action: 'edit',
    label: t('LABEL_MGMT.FORM.EDIT'),
    icon: 'i-lucide-pencil',
    disabled: !!loading.value[label.id],
  },
  {
    action: 'delete',
    label: t('LABEL_MGMT.FORM.DELETE'),
    icon: 'i-lucide-trash',
    disabled: !!loading.value[label.id],
  },
];

const handleLabelAction = (label, { action }) => {
  if (action === 'edit') openEditPopup(label);
  if (action === 'delete') openDeletePopup(label);
};

const fetchConversationCounts = async () => {
  try {
    const { data } = await LabelsAPI.getConversationCounts();
    conversationCounts.value = data.payload;
  } catch {
    conversationCounts.value = false;
  }
};
const usageOf = label =>
  conversationCounts.value
    ? conversationCounts.value[label.id] || 0
    : conversationCounts.value;

const isOnSidebar = label =>
  pendingSidebar[label.id] ?? Boolean(label.show_on_sidebar);
const toggleSidebar = async (label, value) => {
  if (label.id in pendingSidebar) return;
  pendingSidebar[label.id] = value;
  try {
    await store.dispatch('labels/update', {
      id: label.id,
      show_on_sidebar: value,
    });
  } catch {
    useAlert(t('LABEL_MGMT.EDIT.API.ERROR_MESSAGE'));
  } finally {
    delete pendingSidebar[label.id];
  }
};

onBeforeMount(() => {
  store.dispatch('labels/get');
  fetchConversationCounts();
});
const columns = computed(() => [
  {
    priority: 'essential',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    key: 'title',
    sortKey: 'title',
    label: t('LABEL_MGMT.LIST.TABLE_HEADER.LABEL'),
  },
  {
    priority: 'extra',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    subtitle: true,
    key: 'description',
    label: t('LABEL_MGMT.LIST.TABLE_HEADER.WHEN_TO_USE'),
  },
  {
    priority: 'useful',
    minWidth: 10,
    maxWidth: 14,
    key: 'conversations',
    sortKey: 'conversations',
    sortValue: usageOf,
    numeric: true,
    label: t('LABEL_MGMT.LIST.TABLE_HEADER.CONVERSATIONS'),
  },
  {
    priority: 'extra',
    minWidth: 9,
    maxWidth: 12,
    key: 'sidebar',
    sortKey: 'sidebar',
    value: isOnSidebar,
    cardValueVisible: () => true,
    filter: {
      value: isOnSidebar,
      options: [
        { value: true, label: t('CHOICE_TOGGLE.YES') },
        { value: false, label: t('CHOICE_TOGGLE.NO') },
      ],
    },
    label: t('LABEL_MGMT.LIST.TABLE_HEADER.SIDEBAR'),
  },
]);
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching"
    :loading-message="$t('LABEL_MGMT.LOADING')"
    :no-records-found="!records.length"
    :no-records-message="$t('LABEL_MGMT.LIST.404')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('LABEL_MGMT.HEADER')"
        :description="$t('LABEL_MGMT.DESCRIPTION')"
        :link-text="$t('LABEL_MGMT.LEARN_MORE')"
        feature-name="labels"
      >
        <template #actions>
          <SettingsPresetLibrary
            area="labels"
            @activated="store.dispatch('labels/get')"
          />
          <SettingsHeaderAction
            :label="$t('LABEL_MGMT.HEADER_BTN_TXT')"
            @click="openAddPopup"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #loading>
      <CompactTable
        is-loading
        :label="$t('LABEL_MGMT.HEADER')"
        :columns="columns"
      />
    </template>
    <template #body>
      <ListTable
        :label="$t('LABEL_MGMT.HEADER')"
        :columns="columns"
        :rows="records"
        :search="searchRecords"
        :search-placeholder="t('LABEL_MGMT.SEARCH_PLACEHOLDER')"
        :count-label="count => t('LABEL_MGMT.COUNT', { n: count })"
        :row-label="row => row.title"
        :row-actions="isAdmin ? getLabelMenuItems : null"
        :selectable="isAdmin"
        :selected-ids="[...selectedIds]"
        :select-all-label="$t('LABEL_MGMT.BULK.SELECT_ALL')"
        :select-label="
          row => $t('LABEL_MGMT.BULK.SELECT', { title: row.title })
        "
        @toggle-row="toggleRow"
        @toggle-all="toggleAll"
        @action="({ row, action }) => handleLabelAction(row, { action })"
      >
        <template #toolbar="{ rows: visibleRows }">
          <LabelBulkDelete
            v-if="isAdmin"
            v-model="selectedIds"
            :items="visibleRows"
            @deleted="fetchConversationCounts"
          />
        </template>
        <template #title="{ row }">
          <woot-label
            :title="row.title"
            :color="row.color"
            variant="smooth"
            small
            class="!mb-0 !me-0 align-middle"
          />
        </template>
        <template #cell-conversations="{ row }">
          <LabelUsage :title="row.title" :count="usageOf(row)" />
        </template>
        <template #cell-sidebar="{ row }">
          <Switch
            :model-value="isOnSidebar(row)"
            :disabled="!isAdmin"
            :aria-label="
              $t('LABEL_MGMT.LIST.TOGGLE_SIDEBAR', { title: row.title })
            "
            class="block disabled:cursor-not-allowed disabled:opacity-50"
            @update:model-value="toggleSidebar(row, $event)"
          />
        </template>
        <template #meta="{ row }">
          <span class="block truncate">{{ row.description }}</span>
          <LabelUsage :title="row.title" :count="usageOf(row)" with-unit />
        </template>
        <template #trailing="{ row }">
          <Switch
            :model-value="isOnSidebar(row)"
            :disabled="!isAdmin"
            :aria-label="
              $t('LABEL_MGMT.LIST.TOGGLE_SIDEBAR', { title: row.title })
            "
            class="block disabled:cursor-not-allowed disabled:opacity-50"
            @update:model-value="toggleSidebar(row, $event)"
          />
        </template>
      </ListTable>
    </template>

    <woot-modal v-model:show="showAddPopup" :on-close="hideAddPopup">
      <AddLabel @close="hideAddPopup" />
    </woot-modal>

    <woot-modal v-model:show="showEditPopup" :on-close="hideEditPopup">
      <EditLabel :selected-response="selectedLabel" @close="hideEditPopup" />
    </woot-modal>

    <woot-delete-modal
      v-model:show="showDeleteConfirmationPopup"
      :on-close="closeDeletePopup"
      :on-confirm="confirmDeletion"
      :title="$t('LABEL_MGMT.DELETE.CONFIRM.TITLE')"
      :message="$t('LABEL_MGMT.DELETE.CONFIRM.MESSAGE')"
      :message-value="deleteMessage"
      :confirm-text="$t('LABEL_MGMT.DELETE.CONFIRM.YES')"
      :reject-text="$t('LABEL_MGMT.DELETE.CONFIRM.NO')"
    />
  </SettingsLayout>
</template>
