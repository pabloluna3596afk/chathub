<script setup>
import { onBeforeMount, computed, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useContactPermissions } from 'dashboard/composables/useContactPermissions';
import { debounce } from '@chatwoot/utils';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import ContactListHeaderWrapper from 'dashboard/components-next/Contacts/ContactsHeader/ContactListHeaderWrapper.vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import {
  useContactOwner,
  hasContactOwnerFilter,
} from 'dashboard/composables/useContactOwner';
import Banner from 'dashboard/components-next/banner/Banner.vue';
import filterQueryGenerator from 'dashboard/helper/filterQueryGenerator';
import { normalizeContactsPerPage } from 'dashboard/helper/contactTableColumns';

import ContactsListLayout from 'dashboard/components-next/Contacts/ContactsListLayout.vue';
import ContactEmptyState from 'dashboard/components-next/Contacts/EmptyState/ContactEmptyState.vue';
import ContactsList from 'dashboard/components-next/Contacts/Pages/ContactsList.vue';
import ContactsBulkActionBar from '../components/ContactsBulkActionBar.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';
import BulkActionsAPI from 'dashboard/api/bulkActions';

// Only order backed by index_contacts_on_account_id_and_last_activity_at
const DEFAULT_SORT = '-last_activity_at';
const DEBOUNCE_DELAY = 300;

const { contactOwnerEnabled } = useContactOwner();
const blockedOwnerFilter = ref(false);
const store = useStore();
const { visibility } = useContactPermissions();
const route = useRoute();
const router = useRouter();
const { t } = useI18n();

const { updateUISettings, uiSettings } = useUISettings();

const contacts = useMapGetter('contacts/getContactsList');
const uiFlags = useMapGetter('contacts/getUIFlags');
const customViewsUiFlags = useMapGetter('customViews/getUIFlags');
const segments = useMapGetter('customViews/getContactCustomViews');
const appliedFilters = useMapGetter('contacts/getAppliedContactFilters');
const meta = useMapGetter('contacts/getMeta');

const contactListHeaderWrapper = ref(null);
const parseSortSettings = (sortString = '') => {
  const sortValue =
    !contactOwnerEnabled.value &&
    sortString.replace(/^-/, '') === 'assigned_agent'
      ? DEFAULT_SORT
      : sortString || DEFAULT_SORT;
  const hasDescending = sortValue.startsWith('-');
  return {
    sort: hasDescending ? sortValue.slice(1) : sortValue,
    order: hasDescending ? '-' : '',
  };
};

const { contacts_sort_by: contactSortBy = '' } = uiSettings.value ?? {};
const { sort: initialSort, order: initialOrder } = parseSortSettings(
  route.query.sort || contactSortBy
);

const tableState = ref({
  ...initialTableState(),
  query: route.query.search || '',
  page: Number(route.query.page) || 1,
  sort: initialSort,
  order: initialOrder,
  perPage: normalizeContactsPerPage(
    route.query.perPage || uiSettings.value?.contacts_per_page
  ),
});
const itemsPerPage = computed(() => tableState.value.perPage);

const searchQuery = computed(() => tableState.value.query || undefined);
const searchValue = computed({
  get: () => tableState.value.query,
  set: query => {
    tableState.value.query = query;
  },
});
const pageNumber = computed(() => tableState.value.page);

const activeLabel = computed(() => route.params.label);
const activeSegmentId = computed(() => route.params.segmentId);
const isFetchingList = computed(
  () =>
    uiFlags.value.isFetching ||
    (!!activeSegmentId.value && customViewsUiFlags.value.isFetching)
);
const totalItems = computed(() => meta.value?.totalCount ?? meta.value?.count);

const selectedContactIds = ref([]);
const selectAllMatching = ref(false);
const isBulkActionLoading = ref(false);
const bulkDeleteDialogRef = ref(null);
const selectedCount = computed(() =>
  selectAllMatching.value
    ? Number(totalItems.value || 0)
    : selectedContactIds.value.length
);
const bulkDeleteDialogTitle = computed(() =>
  selectedCount.value > 1
    ? t('CONTACTS_BULK_ACTIONS.DELETE_DIALOG.TITLE')
    : t('CONTACTS_BULK_ACTIONS.DELETE_DIALOG.SINGULAR_TITLE')
);
const bulkDeleteDialogDescription = computed(() =>
  selectedCount.value > 1
    ? t('CONTACTS_BULK_ACTIONS.DELETE_DIALOG.DESCRIPTION', {
        count: selectedCount.value,
      })
    : t('CONTACTS_BULK_ACTIONS.DELETE_DIALOG.SINGULAR_DESCRIPTION')
);
const bulkDeleteDialogConfirmLabel = computed(() =>
  selectedCount.value > 1
    ? t('CONTACTS_BULK_ACTIONS.DELETE_DIALOG.CONFIRM_MULTIPLE')
    : t('CONTACTS_BULK_ACTIONS.DELETE_DIALOG.CONFIRM_SINGLE')
);
const hasSelection = computed(() => selectedCount.value > 0);
const activeSegment = computed(() => {
  if (!activeSegmentId.value) return undefined;
  return segments.value.find(view => view.id === Number(activeSegmentId.value));
});

const hasContacts = computed(() => contacts.value.length > 0);
const isContactIndexView = computed(
  () => route.name === 'contacts_dashboard_index' && pageNumber.value === 1
);
const isActiveView = computed(() => route.name === 'contacts_dashboard_active');
const hasAppliedFilters = computed(() => {
  return appliedFilters.value.length > 0;
});

// Filters of the current view: a saved segment or the ones the person applied.
const filterPayload = computed(() => {
  if (activeSegmentId.value) return activeSegment.value?.query;
  if (activeLabel.value || isActiveView.value || !hasAppliedFilters.value) {
    return undefined;
  }
  return filterQueryGenerator(appliedFilters.value);
});
const showEmptyStateLayout = computed(() => {
  return (
    !searchQuery.value &&
    !hasContacts.value &&
    isContactIndexView.value &&
    !hasAppliedFilters.value
  );
});
const headerTitle = computed(() => {
  if (searchQuery.value) return t('CONTACTS_LAYOUT.HEADER.SEARCH_TITLE');
  if (isActiveView.value) return t('CONTACTS_LAYOUT.HEADER.ACTIVE_TITLE');
  if (activeSegmentId.value) return activeSegment.value?.name;
  if (activeLabel.value) return `#${activeLabel.value}`;
  return t('CONTACTS_LAYOUT.HEADER.TITLE');
});

const emptyStateMessage = computed(() => {
  if (isActiveView.value)
    return t('CONTACTS_LAYOUT.EMPTY_STATE.ACTIVE_EMPTY_STATE_TITLE');
  if (!searchQuery.value || hasAppliedFilters.value)
    return t('CONTACTS_LAYOUT.EMPTY_STATE.LIST_EMPTY_STATE_TITLE');
  return t('CONTACTS_LAYOUT.EMPTY_STATE.SEARCH_EMPTY_STATE_TITLE');
});

const visibleContactIds = computed(() =>
  contacts.value.map(contact => contact.id)
);

const clearSelection = () => {
  selectedContactIds.value = [];
  selectAllMatching.value = false;
};

const openBulkDeleteDialog = () => {
  if (
    !selectedContactIds.value.length ||
    isBulkActionLoading.value ||
    selectAllMatching.value
  ) {
    return;
  }
  bulkDeleteDialogRef.value?.open?.();
};

const normalizeContactId = id => {
  if (id != null && typeof id === 'object') {
    return Number(id.id);
  }
  return Number(id);
};

const toggleSelectAll = shouldSelect => {
  selectAllMatching.value = false;
  const currentSelection = new Set(
    selectedContactIds.value.map(id => normalizeContactId(id))
  );
  if (shouldSelect) {
    visibleContactIds.value.forEach(id => currentSelection.add(Number(id)));
  } else {
    visibleContactIds.value.forEach(id => currentSelection.delete(Number(id)));
  }
  selectedContactIds.value = Array.from(currentSelection);
};

const selectAllMatchingContacts = () => {
  selectAllMatching.value = true;
  selectedContactIds.value = visibleContactIds.value.map(id =>
    normalizeContactId(id)
  );
};

const toggleContactSelection = ({ id, value }) => {
  selectAllMatching.value = false;
  const contactId = normalizeContactId(id);
  if (Number.isNaN(contactId)) return;

  const isAlreadySelected = selectedContactIds.value.some(
    selectedId => normalizeContactId(selectedId) === contactId
  );
  const shouldSelect = value ?? !isAlreadySelected;

  if (shouldSelect && !isAlreadySelected) {
    selectedContactIds.value = [...selectedContactIds.value, contactId];
  } else if (!shouldSelect && isAlreadySelected) {
    selectedContactIds.value = selectedContactIds.value.filter(
      selectedId => normalizeContactId(selectedId) !== contactId
    );
  }
};

const buildSortAttr = () =>
  !contactOwnerEnabled.value && tableState.value.sort === 'assigned_agent'
    ? DEFAULT_SORT
    : `${tableState.value.order}${tableState.value.sort}`;

const updatePageParam = (page, search = '') => {
  const query = {
    ...route.query,
    page: page.toString(),
    sort: buildSortAttr(),
    perPage: String(itemsPerPage.value),
    ...(search ? { search } : {}),
  };

  if (!search) {
    delete query.search;
  }

  searchValue.value = search;
  tableState.value.page = page;
  router.replace({ query });
};

const getCommonFetchParams = (page = 1) => ({
  page,
  sortAttr: buildSortAttr(),
  label: activeLabel.value,
  perPage: itemsPerPage.value,
});

const fetchContacts = async (page = 1, options = {}) => {
  const { clearSelection: shouldClearSelection = true } = options;
  if (shouldClearSelection) {
    clearSelection();
  }
  blockedOwnerFilter.value = false;
  store.dispatch('contacts/clearContactFilters');
  updatePageParam(page);
  await store.dispatch('contacts/get', getCommonFetchParams(page));
};

const fetchSavedOrAppliedFilteredContact = async (
  payload,
  page = 1,
  options = {}
) => {
  if (!activeSegmentId.value && !hasAppliedFilters.value) return;
  const { search = searchQuery.value || '' } = options;
  blockedOwnerFilter.value =
    !contactOwnerEnabled.value && hasContactOwnerFilter(payload);
  if (blockedOwnerFilter.value) return;

  const { clearSelection: shouldClearSelection = true } = options;
  if (shouldClearSelection) {
    clearSelection();
  }

  updatePageParam(page, search);
  await store.dispatch('contacts/filter', {
    ...getCommonFetchParams(page),
    queryPayload: payload,
    ...(search ? { search } : {}),
  });
};

const fetchActiveContacts = async (page = 1, options = {}) => {
  const { clearSelection: shouldClearSelection = true } = options;
  if (shouldClearSelection) {
    clearSelection();
  }

  store.dispatch('contacts/clearContactFilters');
  updatePageParam(page);
  await store.dispatch('contacts/active', {
    page,
    sortAttr: buildSortAttr(),
    perPage: itemsPerPage.value,
  });
};

const searchContacts = debounce(async (value, page = 1, options = {}) => {
  const { clearSelection: shouldClearSelection = true } = options;

  if (shouldClearSelection) clearSelection();
  searchValue.value = value;

  if (filterPayload.value) {
    await fetchSavedOrAppliedFilteredContact(filterPayload.value, page, {
      clearSelection: false,
      search: value,
    });
    return;
  }

  if (!value) {
    updatePageParam(page);
    await fetchContacts(page, { clearSelection: false });
    return;
  }

  updatePageParam(page, value);
  await store.dispatch('contacts/search', {
    ...getCommonFetchParams(page),
    search: value,
    append: false,
  });
}, DEBOUNCE_DELAY);

const fetchContactsBasedOnContext = async (page, options = {}) => {
  const { clearSelection: shouldClearSelection = true } = options;
  if (shouldClearSelection) {
    clearSelection();
  }
  if (searchQuery.value) {
    await searchContacts(searchQuery.value, page, {
      clearSelection: shouldClearSelection,
    });
    return;
  }
  // Reset the search value when we change the view
  searchValue.value = '';
  // If we're on the active route, fetch active contacts
  if (isActiveView.value) {
    await fetchActiveContacts(page, {
      clearSelection: shouldClearSelection,
    });
    return;
  }
  // If there are applied filters or active segment with query
  if (filterPayload.value) {
    await fetchSavedOrAppliedFilteredContact(filterPayload.value, page, {
      clearSelection: shouldClearSelection,
    });
    return;
  }
  // Default case: fetch regular contacts + label
  await fetchContacts(page, {
    clearSelection: shouldClearSelection,
  });
};

const clearFilters = async () => {
  store.dispatch('contacts/clearContactFilters');
  if (searchValue.value) {
    await searchContacts(searchValue.value);
    return;
  }
  await fetchContacts();
};

const scheduleContactsRefetchAfterBulk = () => {
  fetchContactsBasedOnContext(pageNumber.value);
  // Bulk label jobs are async; refetch again so chips catch up after Sidekiq.
  setTimeout(() => fetchContactsBasedOnContext(pageNumber.value), 1500);
  setTimeout(() => fetchContactsBasedOnContext(pageNumber.value), 3000);
};

const buildBulkLabelPayload = labelsPayload => {
  const base = {
    type: 'Contact',
    labels: labelsPayload,
  };

  if (selectAllMatching.value) {
    const payload = {
      ...base,
      select_all: true,
      ids: [],
    };

    const query = filterPayload.value;
    if (query) {
      payload.payload = query.payload || query;
    } else if (activeLabel.value) {
      payload.label = activeLabel.value;
    } else if (isActiveView.value) {
      payload.active = true;
    }
    if (searchQuery.value) {
      payload.search = searchQuery.value;
    }

    return payload;
  }

  const ids = [
    ...new Set(selectedContactIds.value.map(id => normalizeContactId(id))),
  ].filter(id => !Number.isNaN(id));

  return { ...base, ids };
};

const assignLabels = async labels => {
  if (
    !labels.length ||
    (!selectedContactIds.value.length && !selectAllMatching.value)
  ) {
    return;
  }

  isBulkActionLoading.value = true;
  try {
    await BulkActionsAPI.create(buildBulkLabelPayload({ add: labels }));
    useAlert(t('CONTACTS_BULK_ACTIONS.ASSIGN_LABELS_SUCCESS'));
    clearSelection();
    scheduleContactsRefetchAfterBulk();
  } catch (error) {
    useAlert(t('CONTACTS_BULK_ACTIONS.ASSIGN_LABELS_FAILED'));
  } finally {
    isBulkActionLoading.value = false;
  }
};

const removeLabels = async labels => {
  if (
    !labels.length ||
    (!selectedContactIds.value.length && !selectAllMatching.value)
  ) {
    return;
  }

  isBulkActionLoading.value = true;
  try {
    await BulkActionsAPI.create(buildBulkLabelPayload({ remove: labels }));
    useAlert(t('CONTACTS_BULK_ACTIONS.REMOVE_LABELS_SUCCESS'));
    clearSelection();
    scheduleContactsRefetchAfterBulk();
  } catch (error) {
    useAlert(t('CONTACTS_BULK_ACTIONS.REMOVE_LABELS_FAILED'));
  } finally {
    isBulkActionLoading.value = false;
  }
};

const deleteContacts = async () => {
  if (!selectedContactIds.value.length) {
    return;
  }

  isBulkActionLoading.value = true;
  const idsToDelete = [...selectedContactIds.value];
  try {
    const { deletedIds, failed } = await store.dispatch(
      'contacts/deleteMany',
      idsToDelete
    );

    bulkDeleteDialogRef.value?.close?.();

    if (deletedIds.length) {
      useAlert(t('CONTACTS_BULK_ACTIONS.DELETE_SUCCESS'));
      clearSelection();
    }

    if (failed.length) {
      useAlert(
        deletedIds.length
          ? t('CONTACTS_BULK_ACTIONS.DELETE_PARTIAL_FAILED', {
              count: failed.length,
            })
          : t('CONTACTS_BULK_ACTIONS.DELETE_FAILED')
      );
    }

    await fetchContactsBasedOnContext(pageNumber.value, {
      clearSelection: false,
    });
  } finally {
    isBulkActionLoading.value = false;
  }
};

const clearTableFilters = () => {
  tableState.value.query = '';
  fetchContacts(1, { clearSelection: false });
};

const handleTableState = next => {
  const previous = tableState.value;
  tableState.value = next;
  if (next.sort !== previous.sort || next.order !== previous.order) {
    updateUISettings({ contacts_sort_by: buildSortAttr() });
  }
  if (next.perPage !== previous.perPage) {
    updateUISettings({ contacts_per_page: next.perPage });
  }
  fetchContactsBasedOnContext(next.page, { clearSelection: false });
};

const createContact = async contact => {
  await store.dispatch('contacts/create', contact);
  await fetchContactsBasedOnContext(pageNumber.value);
};

const onContactCreated = () => {
  fetchContactsBasedOnContext(pageNumber.value);
};

watch(contactOwnerEnabled, () => {
  const { sort, order } = parseSortSettings(uiSettings.value?.contacts_sort_by);
  Object.assign(tableState.value, { sort, order });
  fetchContactsBasedOnContext(pageNumber.value);
});

watch(hasSelection, value => {
  if (!value) {
    bulkDeleteDialogRef.value?.close?.();
  }
});

watch(
  [activeLabel, activeSegment, isActiveView],
  () => {
    tableState.value.page = Number(route.query.page) || 1;
    tableState.value.query = route.query.search || '';
    fetchContactsBasedOnContext(tableState.value.page);
  },
  { deep: true }
);
watch(
  () => route.query,
  query => {
    const { sort, order } = parseSortSettings(query.sort || buildSortAttr());
    const next = {
      ...tableState.value,
      query: query.search || '',
      page: Number(query.page) || 1,
      perPage: normalizeContactsPerPage(query.perPage || itemsPerPage.value),
      sort,
      order,
    };
    if (
      ['query', 'page', 'perPage', 'sort', 'order'].some(
        key => next[key] !== tableState.value[key]
      )
    ) {
      tableState.value = next;
      fetchContactsBasedOnContext(next.page, { clearSelection: false });
    }
  }
);

onBeforeMount(async () => {
  if (!activeSegmentId.value) {
    if (searchQuery.value) {
      await searchContacts(searchQuery.value, pageNumber.value, {
        clearSelection: false,
      });
      return;
    }
    if (isActiveView.value) {
      await fetchActiveContacts(pageNumber.value);
      return;
    }
    await fetchContactsBasedOnContext(pageNumber.value);
  } else if (activeSegment.value && activeSegmentId.value) {
    await fetchSavedOrAppliedFilteredContact(
      activeSegment.value.query,
      pageNumber.value
    );
  }
});
</script>

<template>
  <div
    class="flex flex-col flex-1 h-full min-h-0 m-0 overflow-hidden bg-n-surface-1"
  >
    <ContactsListLayout
      :header-title="headerTitle"
      :active-segment="activeSegment"
      :is-fetching-list="isFetchingList"
      :has-applied-filters="hasAppliedFilters"
      @clear-filters="clearFilters"
      @open-filter="contactListHeaderWrapper?.onToggleFilters()"
    >
      <template #actions>
        <ComposeConversation>
          <template #trigger>
            <Button
              :label="t('CONTACTS_LAYOUT.HEADER.MESSAGE_BUTTON')"
              intent="primary"
              size="sm"
            />
          </template>
        </ComposeConversation>
      </template>
      <div class="relative flex min-h-0 flex-1 flex-col">
        <Banner
          v-if="blockedOwnerFilter"
          color="amber"
          :action-label="t('CONTACTS_LAYOUT.FILTER.BUTTONS.CLEAR_FILTERS')"
          @action="
            router
              .push({ name: 'contacts_dashboard_index' })
              .then(() => fetchContacts())
          "
        >
          {{ t('CONTACT_OWNER.FILTER_DISABLED') }}
        </Banner>
        <template v-else>
          <ContactsBulkActionBar
            v-if="hasSelection"
            :visible-contact-ids="visibleContactIds"
            :selected-contact-ids="selectedContactIds"
            :total-matching-count="Number(totalItems || 0)"
            :select-all-matching="selectAllMatching"
            :is-loading="isBulkActionLoading"
            @toggle-all="toggleSelectAll"
            @select-all-matching="selectAllMatchingContacts"
            @clear-selection="clearSelection"
            @assign-labels="assignLabels"
            @remove-labels="removeLabels"
            @delete-selected="openBulkDeleteDialog"
          />
          <ContactsList
            :state="tableState"
            :contacts="contacts"
            :selected-contact-ids="selectedContactIds"
            :total="Number(totalItems || 0)"
            :unfiltered-total="meta.unfilteredCount"
            :context-filtered="
              hasAppliedFilters &&
              !activeSegmentId &&
              !activeLabel &&
              !isActiveView
            "
            :searchable="!activeSegmentId && !isActiveView"
            :is-loading="isFetchingList && !hasContacts"
            :is-updating="isFetchingList && hasContacts"
            @clear="clearTableFilters"
            @update:state="handleTableState"
            @toggle-contact="toggleContactSelection"
          >
            <template #toolbar>
              <ContactListHeaderWrapper
                ref="contactListHeaderWrapper"
                :active-segment="activeSegment"
                :segments-id="activeSegmentId"
                :has-applied-filters="hasAppliedFilters"
                :is-label-view="!!activeLabel"
                :is-active-view="isActiveView"
                @apply-filter="fetchSavedOrAppliedFilteredContact"
                @clear-filters="clearFilters"
                @contact-created="onContactCreated"
              />
            </template>
            <template #empty>
              <span v-if="showEmptyStateLayout && visibility === 'inbox'">{{
                t('CUSTOM_ROLE.CONTACT_ACCESS.EMPTY')
              }}</span>
              <ContactEmptyState
                v-else-if="showEmptyStateLayout"
                :title="t('CONTACTS_LAYOUT.EMPTY_STATE.TITLE')"
                :subtitle="t('CONTACTS_LAYOUT.EMPTY_STATE.SUBTITLE')"
                :button-label="t('CONTACTS_LAYOUT.EMPTY_STATE.BUTTON_LABEL')"
                @create="createContact"
              />
              <span v-else>{{ emptyStateMessage }}</span>
            </template>
          </ContactsList>
          <Dialog
            v-if="selectedCount"
            ref="bulkDeleteDialogRef"
            type="alert"
            :title="bulkDeleteDialogTitle"
            :description="bulkDeleteDialogDescription"
            :confirm-button-label="bulkDeleteDialogConfirmLabel"
            :is-loading="isBulkActionLoading"
            @confirm="deleteContacts"
          />
        </template>
      </div>
    </ContactsListLayout>
  </div>
</template>
