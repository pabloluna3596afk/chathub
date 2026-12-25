<script setup>
import SettingsPresetLibrary from 'dashboard/components-next/preset/SettingsPresetLibrary.vue';
import { useAlert } from 'dashboard/composables';
import { computed, onBeforeMount, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { picoSearch } from '@chatwoot/pico-search';
import LabelsAPI from 'dashboard/api/labels';

import AddLabel from './AddLabel.vue';
import EditLabel from './EditLabel.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import LabelUsage from './LabelUsage.vue';

const getters = useStoreGetters();
const store = useStore();
const { t } = useI18n();
const { isAdmin } = useAdmin();

const loading = ref({});
const showAddPopup = ref(false);
const showEditPopup = ref(false);
const showDeleteConfirmationPopup = ref(false);
const selectedLabel = ref({});
const searchQuery = ref('');
// null while loading; false when they could not be read.
const conversationCounts = ref(null);
// What the person just chose, until the server answers.
const pendingSidebar = reactive({});

const records = computed(() => getters['labels/getLabels'].value);

const filteredRecords = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return records.value;
  return picoSearch(records.value, query, [
    { name: 'title', weight: 4 },
    'description',
  ]);
});
const uiFlags = computed(() => getters['labels/getUIFlags'].value);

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
    key: 'title',
    label: t('LABEL_MGMT.LIST.TABLE_HEADER.LABEL'),
    class: 'w-1/4 lg:w-[21%]',
  },
  {
    key: 'description',
    label: t('LABEL_MGMT.LIST.TABLE_HEADER.WHEN_TO_USE'),
  },
  {
    key: 'conversations',
    label: t('LABEL_MGMT.LIST.TABLE_HEADER.CONVERSATIONS'),
    class: 'w-32 lg:w-[16%]',
  },
  {
    key: 'sidebar',
    label: t('LABEL_MGMT.LIST.TABLE_HEADER.SIDEBAR'),
    class: 'w-28 lg:w-[14%]',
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
        v-model:search-query="searchQuery"
        :title="$t('LABEL_MGMT.HEADER')"
        :description="$t('LABEL_MGMT.DESCRIPTION')"
        :link-text="$t('LABEL_MGMT.LEARN_MORE')"
        :search-placeholder="$t('LABEL_MGMT.SEARCH_PLACEHOLDER')"
        feature-name="labels"
      >
        <template v-if="records?.length" #count>
          <span class="text-body-main text-n-slate-11">
            {{ $t('LABEL_MGMT.COUNT', { n: records.length }) }}
          </span>
        </template>
        <template #actions>
          <SettingsPresetLibrary
            area="labels"
            @activated="store.dispatch('labels/get')"
          />
          <Button
            :label="$t('LABEL_MGMT.HEADER_BTN_TXT')"
            size="sm"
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
      <p
        v-if="records.length && searchQuery && !filteredRecords.length"
        class="py-20 text-center text-body-main text-n-slate-11"
      >
        {{ $t('LABEL_MGMT.NO_RESULTS') }}
      </p>
      <CompactTable
        :label="$t('LABEL_MGMT.HEADER')"
        :columns="columns"
        :rows="filteredRecords"
        :row-label="row => row.title"
        :row-actions="getLabelMenuItems"
        @action="({ row, action }) => handleLabelAction(row, { action })"
      >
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
          <span class="block truncate">{{ row.description || '—' }}</span>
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
      </CompactTable>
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
