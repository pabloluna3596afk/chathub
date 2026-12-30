<script setup>
import SettingsPresetLibrary from 'dashboard/components-next/preset/SettingsPresetLibrary.vue';
import { useAlert } from 'dashboard/composables';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { plainCannedContent } from './plainCannedContent';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import { useMediaQuery } from '@vueuse/core';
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
const CannedResponseView = defineAsyncComponent(
  () => import('./CannedResponseView.vue')
);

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
const showViewPopup = ref(false);
const showDeleteConfirmationPopup = ref(false);
const showRejectPopup = ref(false);
const rejectionReason = ref('');
const responseToReject = ref(null);
const activeResponse = ref({});
const cannedResponseAPI = ref({ message: '' });

// Hidden columns would be lost on a phone: show every row as a card there.
const isPhone = useMediaQuery('(max-width: 767px)');

const records = computed(() => getters.getSortedCannedResponses.value('asc'));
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
  { value: 'mine', label: t('CANNED_MGMT.FILTER_VISIBILITY.MINE') },
  { value: 'account', label: t('CANNED_MGMT.FILTER_VISIBILITY.ACCOUNT') },
]);

const categoryOptions = computed(() => {
  const options = categories.value.map(category => ({
    value: category,
    label: category,
  }));
  if (hasUncategorized.value) {
    options.push({
      value: '',
      label: t('CANNED_MGMT.UNCATEGORIZED'),
    });
  }
  return options;
});

const statusOptions = computed(() => [
  { value: 'pending', label: t('CANNED_MGMT.FILTER_VISIBILITY.PENDING') },
  { value: 'approved', label: t('CANNED_MGMT.FILTER_VISIBILITY.APPROVED') },
  { value: 'rejected', label: t('CANNED_MGMT.FILTER_VISIBILITY.REJECTED') },
]);

const matchesVisibility = (item, value) =>
  value === 'mine'
    ? item.created_by_id === currentUser.value?.id
    : item.visibility === 'global';

const canEditItem = item =>
  isAdmin.value ||
  (item.visibility !== 'global' &&
    item.created_by_id === currentUser.value?.id);

const accountT = key => t(key, currentAccount.value?.locale || 'en');

const formatDate = value => {
  if (!value) return t('CANNED_MGMT.TRACE.NOT_AVAILABLE');
  return new Intl.DateTimeFormat(currentAccount.value?.locale || 'en', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: 'UTC',
  }).format(new Date(value));
};

const personName = person => person?.available_name || person?.email || '';
const trace = (person, date) =>
  person ? `${personName(person)} · ${formatDate(date)}` : '';

const statusLabel = item =>
  ({
    pending: accountT('CANNED_MGMT.STATUS_LABEL.pending'),
    approved: accountT('CANNED_MGMT.STATUS_LABEL.approved'),
    rejected: accountT('CANNED_MGMT.STATUS_LABEL.rejected'),
  })[item.approval_status] || '';

const visibilityLabel = item =>
  ({
    personal: accountT('CANNED_MGMT.VISIBILITY_ICON_LABEL.personal'),
    global: accountT('CANNED_MGMT.VISIBILITY_ICON_LABEL.global'),
  })[item.visibility] || '';

const STATUS_ICONS = {
  pending: 'i-lucide-clock text-n-amber-11',
  approved: 'i-lucide-circle-check text-n-teal-11',
  rejected: 'i-lucide-circle-x text-n-ruby-9',
};
const VISIBILITY_ICONS = {
  global: 'i-lucide-building-2 text-n-brand',
  personal: 'i-lucide-user-round text-n-slate-11',
};

const columns = computed(() => [
  {
    key: 'short_code',
    sortKey: 'short_code',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.SHORT_CODE'),
    priority: 'essential',
    minWidth: 14,
    name: true,
  },
  {
    key: 'category',
    sortKey: 'category',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.CATEGORY'),
    priority: 'useful',
    minWidth: 8,
    maxWidth: 12,
    value: row => row.category || '',
    ...(categoryOptions.value.length && {
      filter: {
        icon: 'i-lucide-tags',
        options: categoryOptions.value,
        matches: (row, value) =>
          normalizeCategory(row.category || '') === normalizeCategory(value),
      },
    }),
  },
  {
    key: 'visibility',
    sortKey: 'visibility',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.VISIBILITY'),
    priority: 'useful',
    minWidth: 8,
    maxWidth: 12,
    value: visibilityLabel,
    filter: {
      icon: 'i-lucide-eye',
      options: visibilityOptions.value,
      matches: matchesVisibility,
    },
  },
  {
    key: 'approval_status',
    sortKey: 'approval_status',
    label: t('CANNED_MGMT.LIST.TABLE_HEADER.STATUS'),
    priority: 'useful',
    minWidth: 8,
    maxWidth: 12,
    value: statusLabel,
    ...(isAdmin.value && {
      filter: {
        icon: 'i-lucide-circle-check',
        options: statusOptions.value,
        matches: (row, value) => row.approval_status === value,
      },
    }),
  },
  {
    key: 'created_by',
    sortKey: 'created_at',
    sortValue: row => Date.parse(row.created_at) || 0,
    label: t('CANNED_MGMT.TRACE.CREATED'),
    priority: 'extra',
    minWidth: 12,
    maxWidth: 16,
    value: row => trace(row.created_by, row.created_at),
  },
  {
    key: 'reviewed_by',
    sortKey: 'reviewed_at',
    sortValue: row => Date.parse(row.reviewed_at) || 0,
    label: t('CANNED_MGMT.TRACE.REVIEWED'),
    priority: 'extra',
    minWidth: 14,
    maxWidth: 16,
    value: row => trace(row.reviewed_by, row.reviewed_at),
  },
]);

const searchRecords = (items, query) =>
  picoSearch(items, query, [
    { name: 'short_code', weight: 4 },
    { name: 'category', weight: 2 },
    'content',
  ]);

const listActions = computed(() => [
  {
    key: 'view',
    label: t('CANNED_MGMT.VIEW.BUTTON'),
    icon: 'i-lucide-eye',
    visible: item => !canEditItem(item),
  },
  {
    key: 'copy',
    label: t('CANNED_MGMT.CARDS.COPY_TEXT'),
    icon: 'i-lucide-copy',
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
    visible: canEditItem,
  },
]);
const rowActions = row =>
  listActions.value
    .filter(action => !action.visible || action.visible(row))
    .map(({ key, label, icon }) => ({
      action: key,
      label,
      icon,
      disabled: !!loading.value[row.id],
    }));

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
const openViewPopup = response => {
  activeResponse.value = response;
  showViewPopup.value = true;
};
const hideViewPopup = () => {
  showViewPopup.value = false;
};
const openRow = row =>
  canEditItem(row) ? openEditPopup(row) : openViewPopup(row);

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

const copyCanned = async item => {
  try {
    await navigator.clipboard.writeText(item.content || '');
    useAlert(t('CANNED_MGMT.CARDS.TEXT_COPIED'));
  } catch (error) {
    useAlert(t('CANNED_MGMT.EDIT.API.ERROR_MESSAGE'));
  }
};

const handleListAction = ({ action, row: item }) => {
  if (action === 'view') openViewPopup(item);
  if (action === 'copy') copyCanned(item);
  if (action === 'duplicate') duplicateCanned(item);
  if (action === 'approve-global') approveResponse(item, 'global');
  if (action === 'approve-personal') approveResponse(item, 'personal');
  if (action === 'move-to-account') moveResponse(item, 'global');
  if (action === 'move-to-personal') moveResponse(item, 'personal');
  if (action === 'reject') openRejectPopup(item);
  if (action === 'delete') openDeletePopup(item);
};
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
        <template #actions>
          <SettingsPresetLibrary
            area="canned_responses"
            @activated="store.dispatch('getCannedResponse')"
          />
          <SettingsHeaderAction
            :label="$t('CANNED_MGMT.HEADER_BTN_TXT')"
            @click="openAddPopup"
          />
        </template>
      </BaseSettingsHeader>
    </template>

    <template #body>
      <ListTable
        state-key="canned-responses"
        :label="$t('CANNED_MGMT.HEADER')"
        :columns="columns"
        :rows="records"
        :search="searchRecords"
        :search-placeholder="$t('CANNED_MGMT.SEARCH_PLACEHOLDER')"
        :count-label="count => $t('CANNED_MGMT.COUNT', { n: count })"
        :row-label="row => row.short_code"
        :row-actions="rowActions"
        :empty-message="emptyListMessage"
        clickable
        :stacked="isPhone"
        @row-click="openRow"
        @action="handleListAction"
      >
        <template #title-note="{ row }">
          <span
            class="inline-flex min-w-0 items-center gap-1.5 text-n-slate-11"
          >
            <span class="truncate">{{
              plainCannedContent(row.content, variableLabels)
            }}</span>
            <span
              v-if="row.files?.length"
              class="inline-flex shrink-0 items-center gap-0.5"
              :title="
                $t('CANNED_MGMT.LIST.ATTACHMENTS', { n: row.files.length })
              "
            >
              <Icon icon="i-lucide-paperclip" class="size-3.5" />
              {{ row.files.length }}
            </span>
          </span>
        </template>
        <template #cell-visibility="{ row }">
          <span class="inline-flex items-center gap-1.5">
            <span
              class="size-3.5 shrink-0"
              :class="VISIBILITY_ICONS[row.visibility]"
              aria-hidden="true"
            />
            {{ visibilityLabel(row) }}
          </span>
        </template>
        <template #cell-approval_status="{ row }">
          <span class="inline-flex items-center gap-1.5">
            <span
              class="size-3.5 shrink-0"
              :class="STATUS_ICONS[row.approval_status]"
              aria-hidden="true"
            />
            {{ statusLabel(row) }}
          </span>
        </template>
        <template #card-status="{ row }">
          <span class="block truncate">
            {{ plainCannedContent(row.content, variableLabels) }}
          </span>
          <span class="block truncate">
            {{
              [row.category, visibilityLabel(row), statusLabel(row)]
                .filter(Boolean)
                .join(' · ')
            }}
          </span>
        </template>
      </ListTable>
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

    <CannedResponseView
      v-if="showViewPopup"
      :canned-response="activeResponse"
      :variable-labels="variableLabels"
      @close="hideViewPopup"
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
