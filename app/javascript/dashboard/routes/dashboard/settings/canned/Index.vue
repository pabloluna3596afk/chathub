<script setup>
import SettingsPresetLibrary from 'dashboard/components-next/preset/SettingsPresetLibrary.vue';
import { useAlert } from 'dashboard/composables';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import CannedResponseAttachments from './CannedResponseAttachments.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import { useBreakpoints, breakpointsTailwind } from '@vueuse/core';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import ToolCards from 'dashboard/components-next/ToolList/ToolCards.vue';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsFilterDropdown from '../components/SettingsFilterDropdown.vue';
import { computed, defineAsyncComponent, onMounted, provide, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  useStoreGetters,
  useStore,
  useMapGetter,
} from 'dashboard/composables/store';
import { picoSearch } from '@chatwoot/pico-search';
import { useAdmin } from 'dashboard/composables/useAdmin';

import Button from 'dashboard/components-next/button/Button.vue';

provide('compactActionMenu', true);

const AddCanned = defineAsyncComponent(() => import('./AddCanned.vue'));
const EditCanned = defineAsyncComponent(() => import('./EditCanned.vue'));

defineOptions({
  name: 'CannedResponseSettings',
});

const getters = useStoreGetters();
const store = useStore();
const { t } = useI18n();
const { isAdmin } = useAdmin();
const currentUser = useMapGetter('getCurrentUser');
const currentAccount = useMapGetter('getCurrentAccount');
const customAttributes = useMapGetter('attributes/getAttributes');

const showAddPopup = ref(false);
const loading = ref({});
const showEditPopup = ref(false);
const showDeleteConfirmationPopup = ref(false);
const showRejectPopup = ref(false);
const rejectionReason = ref('');
const responseToReject = ref(null);
const activeResponse = ref({});
const cannedResponseAPI = ref({ message: '' });

const sortOrder = ref('asc');
const searchQuery = ref('');
const selectedCategory = ref('all');
const visibilityFilter = ref('all');
const statusFilter = ref('all');

const records = computed(() =>
  getters.getSortedCannedResponses.value(sortOrder.value)
);
const normalizeCategory = value =>
  value
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .trim()
    .replace(/\s+/g, ' ')
    .toLocaleLowerCase();

const categories = computed(() => {
  const unique = new Map();
  records.value.forEach(item => {
    if (!item.category) return;
    const category = item.category.trim().replace(/\s+/g, ' ');
    const key = normalizeCategory(category);
    if (!unique.has(key)) unique.set(key, category);
  });
  return [...unique.values()].sort((a, b) => a.localeCompare(b));
});

const hasUncategorized = computed(() =>
  records.value.some(item => !item.category)
);

const visibilityOptions = computed(() => [
  { value: 'all', label: t('CANNED_MGMT.FILTER_VISIBILITY.ALL') },
  { value: 'mine', label: t('CANNED_MGMT.FILTER_VISIBILITY.MINE') },
  { value: 'account', label: t('CANNED_MGMT.FILTER_VISIBILITY.ACCOUNT') },
]);

const categoryOptions = computed(() => {
  const options = [
    { value: 'all', label: t('CANNED_MGMT.ALL_CATEGORIES') },
    ...categories.value.map(category => ({
      value: category,
      label: category,
    })),
  ];
  if (hasUncategorized.value) {
    options.push({
      value: '',
      label: t('CANNED_MGMT.UNCATEGORIZED'),
    });
  }
  return options;
});

const visibilityFilteredRecords = computed(() => {
  const userId = currentUser.value?.id;
  if (visibilityFilter.value === 'mine') {
    return records.value.filter(item => item.created_by_id === userId);
  }
  if (visibilityFilter.value === 'account') {
    return records.value.filter(item => item.visibility === 'global');
  }
  return records.value;
});

const statusOptions = computed(() => [
  { value: 'all', label: t('CANNED_MGMT.FILTER_STATUS.ALL') },
  {
    value: 'pending',
    label: t('CANNED_MGMT.FILTER_VISIBILITY.PENDING_COUNT', {
      count: visibilityFilteredRecords.value.filter(
        item => item.approval_status === 'pending'
      ).length,
    }),
  },
  { value: 'approved', label: t('CANNED_MGMT.FILTER_VISIBILITY.APPROVED') },
  { value: 'rejected', label: t('CANNED_MGMT.FILTER_VISIBILITY.REJECTED') },
]);
const statusFilteredRecords = computed(() =>
  statusFilter.value === 'all'
    ? visibilityFilteredRecords.value
    : visibilityFilteredRecords.value.filter(
        item => item.approval_status === statusFilter.value
      )
);

const categoryFilteredRecords = computed(() => {
  if (selectedCategory.value === 'all') return statusFilteredRecords.value;
  if (selectedCategory.value === '') {
    return statusFilteredRecords.value.filter(item => !item.category);
  }
  return statusFilteredRecords.value.filter(
    item =>
      normalizeCategory(item.category || '') ===
      normalizeCategory(selectedCategory.value)
  );
});

const filteredRecords = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return categoryFilteredRecords.value;
  return picoSearch(categoryFilteredRecords.value, query, [
    { name: 'short_code', weight: 4 },
    { name: 'category', weight: 2 },
    'content',
  ]);
});
const listActions = computed(() => [
  {
    key: 'edit',
    icon: 'i-lucide-pencil',
    label: t('CANNED_MGMT.EDIT.BUTTON_TEXT'),
    visible: item =>
      isAdmin.value ||
      (item.visibility !== 'global' &&
        item.created_by_id === currentUser.value?.id),
  },
  {
    key: 'duplicate',
    label: t('CANNED_MGMT.DUPLICATE.TOOLTIP'),
    icon: 'i-lucide-copy',
  },
  {
    key: 'approve-global',
    label: t('CANNED_MGMT.APPROVE.BUTTON'),
    variant: 'success',
    icon: 'i-lucide-check',
    visible: item => isAdmin.value && item.approval_status === 'pending',
  },
  {
    key: 'approve-personal',
    label: t('CANNED_MGMT.APPROVE.PERSONAL'),
    variant: 'success',
    icon: 'i-lucide-user-round-check',
    visible: item => isAdmin.value && item.approval_status === 'pending',
  },
  {
    key: 'move-to-account',
    label: t('CANNED_MGMT.MOVE.TO_ACCOUNT'),
    icon: 'i-lucide-building-2',
    visible: item =>
      isAdmin.value &&
      item.approval_status === 'approved' &&
      item.visibility !== 'global',
  },
  {
    key: 'move-to-personal',
    label: t('CANNED_MGMT.MOVE.TO_PERSONAL'),
    icon: 'i-lucide-user-round',
    visible: item =>
      isAdmin.value &&
      item.approval_status === 'approved' &&
      item.visibility === 'global',
  },
  {
    key: 'reject',
    label: t('CANNED_MGMT.REJECT.BUTTON'),
    variant: 'danger',
    icon: 'i-lucide-x',
    visible: item => isAdmin.value && item.approval_status === 'pending',
  },
  {
    key: 'delete',
    label: t('CANNED_MGMT.DELETE.BUTTON_TEXT'),
    variant: 'danger',
    icon: 'i-lucide-trash-2',
    visible: item =>
      isAdmin.value ||
      (item.visibility !== 'global' &&
        item.created_by_id === currentUser.value?.id),
  },
]);
const cardActions = computed(() =>
  listActions.value.filter(action => action.key !== 'edit')
);

const uiFlags = computed(() => getters.getUIFlags.value);

const deleteConfirmText = computed(
  () =>
    `${t('CANNED_MGMT.DELETE.CONFIRM.YES')} ${activeResponse.value.short_code}`
);

const deleteRejectText = computed(
  () =>
    `${t('CANNED_MGMT.DELETE.CONFIRM.NO')} ${activeResponse.value.short_code}`
);

const deleteMessage = computed(() => {
  return ` ${activeResponse.value.short_code} ? `;
});

const emptyListMessage = computed(() =>
  isAdmin.value ? t('CANNED_MGMT.LIST.404') : t('CANNED_MGMT.LIST.404_AGENT')
);

const fetchCannedResponses = async () => {
  try {
    await Promise.all([
      store.dispatch('getCannedResponse'),
      store.dispatch('attributes/get'),
    ]);
  } catch (error) {
    // Ignore Error
  }
};

onMounted(() => {
  fetchCannedResponses();
});

const showAlertMessage = message => {
  loading.value[activeResponse.value.id] = false;
  activeResponse.value = {};
  cannedResponseAPI.value.message = message;
  useAlert(message);
};

const openAddPopup = () => {
  showAddPopup.value = true;
};
const hideAddPopup = () => {
  showAddPopup.value = false;
};

const openEditPopup = response => {
  showEditPopup.value = true;
  activeResponse.value = response;
};
const hideEditPopup = () => {
  showEditPopup.value = false;
};

const openDeletePopup = response => {
  showDeleteConfirmationPopup.value = true;
  activeResponse.value = response;
};

const closeDeletePopup = () => {
  showDeleteConfirmationPopup.value = false;
};

const deleteCannedResponse = async id => {
  try {
    await store.dispatch('deleteCannedResponse', id);
    showAlertMessage(t('CANNED_MGMT.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    const errorMessage =
      error?.message || t('CANNED_MGMT.DELETE.API.ERROR_MESSAGE');
    showAlertMessage(errorMessage);
  }
};

const confirmDeletion = () => {
  loading.value[activeResponse.value.id] = true;
  closeDeletePopup();
  deleteCannedResponse(activeResponse.value.id);
};

const approveResponse = async (item, visibility) => {
  loading.value[item.id] = true;
  try {
    await store.dispatch('approveCannedResponse', {
      id: item.id,
      visibility,
    });
    useAlert(t('CANNED_MGMT.APPROVE.SUCCESS'));
  } catch (error) {
    useAlert(error?.message || t('CANNED_MGMT.APPROVE.ERROR'));
  } finally {
    loading.value[item.id] = false;
  }
};

// Only an administrator can change the scope of an approved response: the server's
// approve endpoint re-approves it with the new visibility.
const moveResponse = async (item, visibility) => {
  loading.value[item.id] = true;
  try {
    await store.dispatch('approveCannedResponse', { id: item.id, visibility });
    useAlert(
      t(
        visibility === 'global'
          ? 'CANNED_MGMT.MOVE.SUCCESS_ACCOUNT'
          : 'CANNED_MGMT.MOVE.SUCCESS_PERSONAL'
      )
    );
  } catch (error) {
    useAlert(error?.message || t('CANNED_MGMT.MOVE.ERROR'));
  } finally {
    loading.value[item.id] = false;
  }
};

const rejectResponse = async item => {
  loading.value[item.id] = true;
  try {
    await store.dispatch('rejectCannedResponse', item.id);
    useAlert(t('CANNED_MGMT.REJECT.SUCCESS'));
  } catch (error) {
    useAlert(error?.message || t('CANNED_MGMT.REJECT.ERROR'));
  } finally {
    loading.value[item.id] = false;
  }
};

const openRejectPopup = item => {
  responseToReject.value = item;
  rejectionReason.value = '';
  showRejectPopup.value = true;
};

const confirmRejection = async () => {
  const item = responseToReject.value;
  showRejectPopup.value = false;
  await rejectResponse(item);
  responseToReject.value = null;
};

const formatDate = value => {
  if (!value) return t('CANNED_MGMT.TRACE.NOT_AVAILABLE');
  return new Intl.DateTimeFormat(currentAccount.value?.locale || 'en', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: 'UTC',
  }).format(new Date(value));
};

const accountT = key => t(key, currentAccount.value?.locale || 'en');

const variableLabels = computed(() => {
  const labels = {
    'contact.name': accountT('CANNED_MGMT.VARIABLES.contact_name'),
    'contact.first_name': accountT('CANNED_MGMT.VARIABLES.contact_first_name'),
    'contact.last_name': accountT('CANNED_MGMT.VARIABLES.contact_last_name'),
    'contact.email': accountT('CANNED_MGMT.VARIABLES.contact_email'),
    'contact.phone': accountT('CANNED_MGMT.VARIABLES.contact_phone'),
    'contact.company_name': accountT(
      'CANNED_MGMT.VARIABLES.contact_company_name'
    ),
    'contact.city': accountT('CANNED_MGMT.VARIABLES.contact_city'),
    'contact.country_code': accountT(
      'CANNED_MGMT.VARIABLES.contact_country_code'
    ),
    'contact.document_number': accountT(
      'CANNED_MGMT.VARIABLES.contact_document_number'
    ),
    'agent.name': accountT('CANNED_MGMT.VARIABLES.agent_name'),
    'conversation.id': accountT('CANNED_MGMT.VARIABLES.conversation_id'),
    'conversation.inbox.name': accountT(
      'CANNED_MGMT.VARIABLES.conversation_inbox_name'
    ),
    'conversation.inbox_name': accountT(
      'CANNED_MGMT.VARIABLES.conversation_inbox_name'
    ),
    'inbox.name': accountT('CANNED_MGMT.VARIABLES.inbox_name'),
    'account.name': accountT('CANNED_MGMT.VARIABLES.account_name'),
    'assistant.name': accountT('CANNED_MGMT.VARIABLES.assistant_name'),
    'appointment.title': accountT('CANNED_MGMT.VARIABLES.appointment_title'),
    'appointment.date': accountT('CANNED_MGMT.VARIABLES.appointment_date'),
    'appointment.time': accountT('CANNED_MGMT.VARIABLES.appointment_time'),
    'appointment.datetime': accountT(
      'CANNED_MGMT.VARIABLES.appointment_datetime'
    ),
  };
  (customAttributes.value || []).forEach(attribute => {
    const { attribute_key: key, attribute_display_name: name } = attribute;
    labels[`contact.custom_attribute['${key}']`] = name;
    labels[`contact.custom_attribute.${key}`] = name;
  });
  labels['contact.custom_attribute'] = accountT(
    'CANNED_MGMT.VARIABLES.unknown_attribute'
  );
  labels['conversation.custom_attribute'] = accountT(
    'CANNED_MGMT.VARIABLES.unknown_attribute'
  );
  labels['company.custom_attribute'] = accountT(
    'CANNED_MGMT.VARIABLES.unknown_attribute'
  );
  return labels;
});

const cardStatusLabel = item =>
  ({
    pending: accountT('CANNED_MGMT.STATUS_LABEL.pending'),
    approved: accountT('CANNED_MGMT.STATUS_LABEL.approved'),
    rejected: accountT('CANNED_MGMT.STATUS_LABEL.rejected'),
  })[item.approval_status];

const cardVisibilityLabel = item =>
  ({
    personal: accountT('CANNED_MGMT.VISIBILITY_ICON_LABEL.personal'),
    global: accountT('CANNED_MGMT.VISIBILITY_ICON_LABEL.global'),
  })[item.visibility];

const uniqueShortCode = baseCode => {
  const taken = new Set(records.value.map(item => item.short_code));
  let candidate = `${baseCode}_copy`;
  let n = 2;
  while (taken.has(candidate)) {
    candidate = `${baseCode}_copy_${n}`;
    n += 1;
  }
  return candidate;
};

const duplicateCanned = async item => {
  loading.value[item.id] = true;
  try {
    const visibility =
      item.visibility === 'global' && !isAdmin.value
        ? 'personal'
        : item.visibility || 'personal';

    await store.dispatch('createCannedResponse', {
      short_code: uniqueShortCode(item.short_code),
      content: item.content,
      category: item.category || null,
      files: (item.files || []).map(file => file.signed_id),
      visibility,
    });
    useAlert(
      isAdmin.value
        ? t('CANNED_MGMT.DUPLICATE.API.SUCCESS_MESSAGE')
        : t('CANNED_MGMT.DUPLICATE.API.SUCCESS_MESSAGE_PENDING')
    );
  } catch (error) {
    useAlert(error?.message || t('CANNED_MGMT.DUPLICATE.API.ERROR_MESSAGE'));
  } finally {
    loading.value[item.id] = false;
  }
};

const handleListAction = ({ action, item }) => {
  if (action === 'edit') openEditPopup(item);
  if (action === 'duplicate') duplicateCanned(item);
  if (action === 'approve-global') approveResponse(item, 'global');
  if (action === 'approve-personal') approveResponse(item, 'personal');
  if (action === 'move-to-account') moveResponse(item, 'global');
  if (action === 'move-to-personal') moveResponse(item, 'personal');
  if (action === 'reject') openRejectPopup(item);
  if (action === 'delete') openDeletePopup(item);
};
const { getPlainText } = useMessageFormatter();
const isMobile = useBreakpoints(breakpointsTailwind).smaller('md');
const previewId = ref(null);
const previewResponse = computed(() =>
  records.value.find(row => row.id === previewId.value)
);
const showPreview = ref(false);
const openPreview = row => {
  previewId.value = row.id;
  showPreview.value = true;
};
const columns = computed(() => [
  {
    key: 'short_code',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.SHORT_CODE'),
    sortKey: 'short_code',
    class: 'w-40',
  },
  {
    key: 'content',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.CONTENT'),
    value: row => getPlainText(row.content),
  },
  {
    key: 'category',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.CATEGORY'),
    class: 'w-32',
  },
  {
    key: 'visibility',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.VISIBILITY'),
    value: cardVisibilityLabel,
    class: 'w-28',
  },
  {
    key: 'status',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.STATUS'),
    value: cardStatusLabel,
    class: 'w-28',
  },
]);
const getResponseActions = item =>
  listActions.value
    .filter(action => !action.visible || action.visible(item))
    .map(action => ({
      ...action,
      action: action.key,
      disabled: !!loading.value[item.id],
    }));
const sortResponses = ({ order }) => {
  sortOrder.value = order === '-' ? 'desc' : 'asc';
};
const handlePreviewAction = payload => {
  showPreview.value = false;
  handleListAction(payload);
};
const editPreview = row => {
  showPreview.value = false;
  openEditPopup(row);
};
const cardProps = computed(() => ({
  actions: cardActions.value,
  titleKey: 'short_code',
  contentKey: 'content',
  statusKey: 'approval_status',
  emptyMessage: t('CANNED_MGMT.NO_RESULTS'),
  moreOptionsLabel: t('CANNED_MGMT.MORE_OPTIONS'),
  showMoreLabel: t('CANNED_MGMT.CARDS.SHOW_MORE'),
  showLessLabel: t('CANNED_MGMT.CARDS.SHOW_LESS'),
  editLabel: t('CANNED_MGMT.EDIT.BUTTON_TEXT'),
  copyLabel: t('CANNED_MGMT.CARDS.COPY_TEXT'),
  copiedLabel: t('CANNED_MGMT.CARDS.TEXT_COPIED'),
  creatorLabel: t('CANNED_MGMT.CARDS.CREATED_BY'),
  reviewerLabel: t('CANNED_MGMT.CARDS.APPROVED_BY'),
  createdAt: item => formatDate(item.created_at),
  reviewedAt: item => formatDate(item.reviewed_at),
  variableLabels: variableLabels.value,
  canEdit: item =>
    isAdmin.value ||
    (item.visibility !== 'global' &&
      item.created_by_id === currentUser.value?.id),
  separateMetadata: true,
  showStateLabels: true,
  statusLabel: cardStatusLabel,
  visibilityLabel: cardVisibilityLabel,
}));
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.fetchingList"
    :loading-message="$t('CANNED_MGMT.LOADING')"
    :no-records-found="!records.length"
    :no-records-message="emptyListMessage"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('CANNED_MGMT.HEADER')"
        :description="$t('CANNED_MGMT.DESCRIPTION')"
        :link-text="$t('CANNED_MGMT.LEARN_MORE')"
        feature-name="canned_responses"
      >
        <template #meta>
          <SearchInput
            v-if="records.length"
            v-model="searchQuery"
            :placeholder="$t('CANNED_MGMT.SEARCH_PLACEHOLDER')"
            clearable
            size="sm"
            class="mt-3 w-full"
          />
        </template>
        <template v-if="records.length" #tabs>
          <div class="flex flex-wrap items-end gap-3">
            <div class="flex min-w-0 flex-col gap-1">
              <span class="text-xs text-n-slate-11">{{
                $t('CANNED_MGMT.LIST.TABLE_HEADER.VISIBILITY')
              }}</span>
              <SettingsFilterDropdown
                v-model="visibilityFilter"
                :options="visibilityOptions"
                icon="i-lucide-eye"
                action-key="visibility"
              />
            </div>
            <div v-if="isAdmin" class="flex min-w-0 flex-col gap-1">
              <span class="text-xs text-n-slate-11">{{
                $t('CANNED_MGMT.LIST.TABLE_HEADER.STATUS')
              }}</span>
              <SettingsFilterDropdown
                v-model="statusFilter"
                :options="statusOptions"
                icon="i-lucide-circle-check"
                action-key="status"
              />
            </div>
            <div
              v-if="categories.length || hasUncategorized"
              class="flex min-w-0 flex-col gap-1"
            >
              <span class="text-xs text-n-slate-11">{{
                $t('CANNED_MGMT.LIST.TABLE_HEADER.CATEGORY')
              }}</span>
              <SettingsFilterDropdown
                v-model="selectedCategory"
                :options="categoryOptions"
                icon="i-lucide-tags"
                action-key="category"
              />
            </div>
          </div>
        </template>
        <template v-if="filteredRecords.length" #count>
          <span class="text-body-main text-n-slate-11">
            {{ $t('CANNED_MGMT.COUNT', { n: filteredRecords.length }) }}
          </span>
        </template>
        <template #actions>
          <SettingsPresetLibrary
            area="canned_responses"
            @activated="store.dispatch('getCannedResponse')"
          />
          <Button
            :label="$t('CANNED_MGMT.HEADER_BTN_TXT')"
            size="sm"
            @click="openAddPopup"
          />
        </template>
      </BaseSettingsHeader>
    </template>

    <template #loading>
      <CompactTable
        is-loading
        :label="$t('CANNED_MGMT.HEADER')"
        :columns="columns"
      />
    </template>
    <template #body>
      <div
        v-if="!filteredRecords.length && !uiFlags.fetchingList"
        class="flex items-center justify-center p-8"
      >
        <span class="text-base text-n-slate-11">
          {{
            !records.length
              ? emptyListMessage
              : searchQuery ||
                  selectedCategory !== 'all' ||
                  visibilityFilter !== 'all' ||
                  statusFilter !== 'all'
                ? $t('CANNED_MGMT.NO_RESULTS')
                : emptyListMessage
          }}
        </span>
      </div>
      <div v-else>
        <CompactTable
          v-if="!isMobile"
          :label="$t('CANNED_MGMT.HEADER')"
          :columns="columns"
          :rows="filteredRecords"
          :row-label="row => row.short_code"
          :row-actions="getResponseActions"
          active-sort="short_code"
          :active-ordering="sortOrder === 'desc' ? '-' : ''"
          clickable
          @row-click="openPreview"
          @update:sort="sortResponses"
          @action="({ row, action }) => handleListAction({ item: row, action })"
        />
        <woot-modal
          v-model:show="showPreview"
          :on-close="() => (showPreview = false)"
        >
          <div class="p-4">
            <ToolCards
              v-if="previewResponse"
              :items="[previewResponse]"
              v-bind="cardProps"
              @edit="editPreview"
              @action="handlePreviewAction"
            >
              <template #attachments="{ item }">
                <CannedResponseAttachments
                  v-if="item.files?.length"
                  :files="item.files"
                />
              </template>
            </ToolCards>
          </div>
        </woot-modal>
        <ToolCards
          v-if="isMobile"
          :items="filteredRecords"
          v-bind="cardProps"
          @edit="openEditPopup"
          @action="handleListAction"
        >
          <template #attachments="{ item }">
            <CannedResponseAttachments
              v-if="item.files?.length"
              :files="item.files"
            />
          </template>
        </ToolCards>
      </div>
    </template>
    <AddCanned
      v-if="showAddPopup"
      :categories="categories"
      :on-close="hideAddPopup"
    />

    <EditCanned
      v-if="showEditPopup"
      :id="activeResponse.id"
      :edshort-code="activeResponse.short_code"
      :edcontent="activeResponse.content"
      :edcategory="activeResponse.category"
      :edvisibility="activeResponse.visibility"
      :files="activeResponse.files"
      :inline-images="activeResponse.inline_images"
      :categories="categories"
      :on-close="hideEditPopup"
    />

    <woot-delete-modal
      v-model:show="showDeleteConfirmationPopup"
      :on-close="closeDeletePopup"
      :on-confirm="confirmDeletion"
      :title="$t('CANNED_MGMT.DELETE.CONFIRM.TITLE')"
      :message="$t('CANNED_MGMT.DELETE.CONFIRM.MESSAGE')"
      :message-value="deleteMessage"
      :confirm-text="deleteConfirmText"
      :reject-text="deleteRejectText"
    />
    <woot-modal v-model:show="showRejectPopup">
      <div class="flex flex-col gap-4 p-6">
        <h3 class="text-heading-3 text-n-slate-12">
          {{ $t('CANNED_MGMT.REJECT.TITLE') }}
        </h3>
        <p class="text-sm text-n-slate-11">
          {{ $t('CANNED_MGMT.REJECT.REASON_NOT_SAVED') }}
        </p>
        <label class="flex flex-col gap-2 text-sm text-n-slate-12">
          {{ $t('CANNED_MGMT.REJECT.REASON_LABEL') }}
          <textarea v-model="rejectionReason" class="min-h-20" />
        </label>
        <div class="flex justify-end gap-2">
          <Button
            :label="$t('CANNED_MGMT.ADD.CANCEL_BUTTON_TEXT')"
            intent="secondary"
            @click="showRejectPopup = false"
          />
          <Button
            :label="$t('CANNED_MGMT.REJECT.BUTTON')"
            intent="destructive"
            @click="confirmRejection"
          />
        </div>
      </div>
    </woot-modal>
  </SettingsLayout>
</template>
