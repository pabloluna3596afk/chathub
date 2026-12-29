<script setup>
import { computed, nextTick, onMounted, onScopeDispose, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { useMediaQuery } from '@vueuse/core';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import OpportunitiesTable from 'dashboard/components-next/SalesPipeline/OpportunitiesTable.vue';
import PipelineBoard from 'dashboard/components-next/SalesPipeline/PipelineBoard.vue';
import OpportunityDetails from 'dashboard/components-next/SalesPipeline/OpportunityDetails.vue';
import { getUserRole } from 'dashboard/helper/permissionsHelper';
import { useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import ContactAPI from 'dashboard/api/contacts';
import { salesErrorText } from 'dashboard/helper/salesError';
import { useSaleAmount } from 'dashboard/composables/useSaleAmount';
import { useUISettings } from 'dashboard/composables/useUISettings';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import {
  OPPORTUNITY_SORT_ORDERS,
  DEFAULT_OPPORTUNITY_SORT,
  opportunitySortFromTable,
} from 'dashboard/helper/opportunityOrder';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import LoadErrorNotice from 'dashboard/components-next/LoadErrorNotice.vue';
import OutlinedSelectField from 'dashboard/components-next/CustomAttributes/OutlinedSelectField.vue';
import EmptyStateLayout from 'dashboard/components-next/EmptyStateLayout.vue';

const route = useRoute();
const router = useRouter();
const store = useStore();
const { t } = useI18n();
const { uiSettings, updateUISettings } = useUISettings();
const pageLoading = ref(true);
const hasLoaded = ref(false);
let loadGeneration = 0;
const accountId = computed(() => Number(route.params.accountId));
useSaleAmount(accountId);
const currentUser = useMapGetter('getCurrentUser');
const isAdmin = computed(
  () => getUserRole(currentUser.value, accountId.value) === 'administrator'
);
const canEdit = computed(() =>
  ['administrator', 'agent'].includes(
    getUserRole(currentUser.value, accountId.value)
  )
);
const isMobile = useMediaQuery('(max-width: 767px)');
const stages = useMapGetter('opportunities/getStages');
const records = useMapGetter('opportunities/getList');
const board = useMapGetter('opportunities/getBoard');
const meta = useMapGetter('opportunities/getMeta');
const activated = useMapGetter('opportunities/isActivated');
const ui = useMapGetter('opportunities/getUIFlags');
const inboxes = useMapGetter('inboxes/getInboxes');
const agents = useMapGetter('agents/getAgents');
const tab = computed(() => (route.name === 'sales_dashboard_board' ? 1 : 0));
const tabs = computed(() => [
  { label: t('SALES_PIPELINE.LIST'), value: 0 },
  { label: t('SALES_PIPELINE.BOARD'), value: 1 },
]);
const search = ref('');
const stageId = ref([]);
const assigneeId = ref([]);
const inboxId = ref([]);
const source = ref([]);
const initialSort = uiSettings.value.sales_pipeline_sort;
const sortOrder = ref(
  OPPORTUNITY_SORT_ORDERS.includes(initialSort)
    ? initialSort
    : DEFAULT_OPPORTUNITY_SORT
);
const sortMenuOpen = ref(false);
const stackedList = ref(false);
const sortItems = computed(() =>
  OPPORTUNITY_SORT_ORDERS.map(value => ({
    value,
    label: t(`SALES_PIPELINE.SORT.${value}`),
    isSelected: sortOrder.value === value,
  }))
);
const listStatus = ref([]);
const selectedId = ref(null);
const compactToolbar = computed(
  () =>
    isMobile.value ||
    selectedId.value !== null ||
    (!tab.value && stackedList.value)
);
const deletingOpportunityId = ref(null);
const createDialog = ref(null);
const createLeaveGuard = ref(null);
const createOpen = ref(false);
const detailsDialog = ref(null);
const opportunityDetails = ref(null);
const pipelineBoard = ref(null);

const boardDropPending = ref(false);
const moveAnnouncement = ref('');
let detailRequestSequence = 0;
const newContactId = ref('');
const newAmount = ref('');
const newAssigneeId = ref('');
const formError = ref('');
const error = computed({
  get: () => ui.value.error,
  set: value =>
    store.commit('opportunities/SET_OPPORTUNITIES_UI_FLAGS', { error: value }),
});
const errorMessage = computed(() =>
  typeof error.value === 'string' ? error.value : t('SALES_PIPELINE.LOAD_ERROR')
);
const contacts = ref([]);
const contactSearch = ref('');
const contactPage = ref(1);
const contactHasMore = ref(false);
const rows = records;
let searchTimer;
const {
  run: runContactSearch,
  abort: abortContactSearch,
  isPending: contactRequests,
} = useAbortableRequest();

const ownerOptions = computed(() => [
  { value: 'all', label: t('SALES_PIPELINE.ALL_OWNERS') },
  { value: '0', label: t('SALES_PIPELINE.UNASSIGNED') },
  ...agents.value.map(agent => ({
    value: agent.id,
    label: agent.name,
    thumbnail: { name: agent.name, src: agent.thumbnail || '' },
  })),
]);
const createAgentOptions = computed(() => [
  {
    id: 0,
    name: t('SALES_PIPELINE.UNASSIGNED'),
    icon: 'i-lucide-user-round-x',
  },
  ...agents.value,
]);
const stageOptions = computed(() => [
  { value: 'all', label: t('SALES_PIPELINE.ALL_STAGES') },
  ...stages.value.map(stage => ({ value: stage.id, label: stage.name })),
]);
const inboxOptions = computed(() => [
  { value: 'all', label: t('SALES_PIPELINE.ALL_INBOXES') },
  ...inboxes.value.map(inbox => ({ value: inbox.id, label: inbox.name })),
]);
const sourceOptions = computed(() => [
  { value: 'all', label: t('SALES_PIPELINE.ALL_SOURCES') },
  ...['manual', 'organic', 'ad', 'campaign', 'repeat', 'import'].map(value => ({
    value,
    label: t(`SALES_PIPELINE.SOURCES.${value}`),
  })),
]);
const statusOptions = computed(() => [
  { value: 'all', label: t('SALES_PIPELINE.ALL_STATUSES') },
  ...['open', 'won', 'lost'].map(value => ({
    value,
    label: t(`SALES_PIPELINE.STATUSES.${value}`),
  })),
]);
const filters = computed(() => [
  {
    key: 'stage',
    label: t('SALES_PIPELINE.STAGE'),
    model: stageId,
    options: stageOptions.value,
  },
  {
    key: 'status',
    label: t('SALES_PIPELINE.STATUS'),
    model: listStatus,
    options: statusOptions.value,
  },
  {
    key: 'owner',
    label: t('SALES_PIPELINE.OWNER'),
    model: assigneeId,
    options: ownerOptions.value,
  },
  {
    key: 'inbox',
    label: t('SALES_PIPELINE.INBOX'),
    model: inboxId,
    options: inboxOptions.value,
  },
  {
    key: 'source',
    label: t('SALES_PIPELINE.SOURCE'),
    model: source,
    options: sourceOptions.value,
  },
]);
const clearFilters = () => {
  [stageId, listStatus, assigneeId, inboxId, source].forEach(filter => {
    filter.value = [];
  });
  search.value = '';
};
const toolbarFilters = computed(() =>
  filters.value.map(({ model, ...filter }) => ({
    ...filter,
    multiple: true,
    options: filter.options.filter(option => option.value !== 'all'),
    value: model.value,
  }))
);
const changeFilter = (key, value) => {
  filters.value.find(filter => filter.key === key).model.value = value;
};
const hasFilters = computed(
  () =>
    search.value || filters.value.some(filter => filter.model.value.length > 0)
);
const contactOptions = computed(() =>
  contacts.value.map(contact => ({
    value: contact.id,
    avatar: { name: contact.name, src: contact.thumbnail || '' },
    // Several contacts can share a name: the phone or email tells them apart.
    label: [contact.name, contact.phone_number || contact.email]
      .filter(Boolean)
      .join(' · '),
  }))
);
// The chosen contact keeps its name after another search replaces the options.
const newContactLabel = ref('');
watch(newContactId, id => {
  newContactLabel.value =
    contactOptions.value.find(option => option.value === id)?.label || '';
});
const selected = computed(() =>
  store.getters['opportunities/getById'](selectedId.value)
);
const listParams = () => ({
  sort: sortOrder.value,
  stage_id: stageId.value.length ? stageId.value : undefined,
  assignee_id: assigneeId.value.length ? assigneeId.value : undefined,
  inbox_id: inboxId.value.length ? inboxId.value : undefined,
  source: source.value.length ? source.value : undefined,
  status: listStatus.value.length ? listStatus.value : undefined,
  q: search.value || undefined,
  page: 1,
});
const fetchList = () =>
  store.dispatch('opportunities/fetchList', {
    accountId: accountId.value,
    params: listParams(),
  });
const fetchBoard = () =>
  store.dispatch('opportunities/fetchBoard', {
    accountId: accountId.value,
    params: {
      ...listParams(),
      page: undefined,
    },
  });
const loadPipelineRecords = async (requestedAccountId, generation) => {
  await store.dispatch('opportunities/fetchPipeline', {
    accountId: requestedAccountId,
  });
  if (generation !== loadGeneration) return;
  if (activated.value) {
    if (!agents.value.length) store.dispatch('agents/get');
    if (!inboxes.value.length) store.dispatch('inboxes/get');
    await (tab.value ? fetchBoard() : fetchList());
  }
};
const loadView = async () => {
  const requestedAccountId = accountId.value;
  loadGeneration += 1;
  const generation = loadGeneration;
  error.value = '';
  pageLoading.value = !hasLoaded.value;
  await store.dispatch('opportunities/setAccount', requestedAccountId);
  try {
    await Promise.all([
      store
        .dispatch('accounts/get', { accountId: requestedAccountId })
        .catch(e => {
          if (generation === loadGeneration) error.value = e;
          throw e;
        }),
      loadPipelineRecords(requestedAccountId, generation),
    ]);
    if (generation === loadGeneration) hasLoaded.value = true;
  } catch (e) {
    // The account request and sales store own their current load error.
  } finally {
    if (generation === loadGeneration) pageLoading.value = false;
  }
};
const restoreFilters = () => {
  const savedSort = uiSettings.value.sales_pipeline_sort;
  sortOrder.value = OPPORTUNITY_SORT_ORDERS.includes(savedSort)
    ? savedSort
    : DEFAULT_OPPORTUNITY_SORT;
  const saved =
    uiSettings.value.sales_pipeline_filters?.[accountId.value] || {};
  Object.entries({ assigneeId, inboxId, source, stageId, listStatus }).forEach(
    ([key, filter]) => {
      const value = saved[key];
      const values = value == null || value === 'all' ? [] : [value].flat();
      if (
        values.length !== filter.value.length ||
        values.some((item, index) => item !== filter.value[index])
      )
        filter.value = values;
    }
  );
};
watch(sortOrder, value => updateUISettings({ sales_pipeline_sort: value }));
watch([assigneeId, inboxId, source, stageId, listStatus], () =>
  updateUISettings({
    sales_pipeline_filters: {
      ...uiSettings.value.sales_pipeline_filters,
      [accountId.value]: {
        assigneeId: assigneeId.value,
        inboxId: inboxId.value,
        source: source.value,
        stageId: stageId.value,
        listStatus: listStatus.value,
      },
    },
  })
);
const navigateToOpportunity = opportunity =>
  router.push({
    name: opportunity.conversationDisplayId
      ? 'inbox_conversation'
      : 'contacts_edit',
    params: {
      accountId: accountId.value,
      ...(opportunity.conversationDisplayId
        ? { conversation_id: opportunity.conversationDisplayId }
        : { contactId: opportunity.contact.id }),
    },
  });
async function openOpportunity(id) {
  if (
    selectedId.value &&
    selectedId.value !== Number(id) &&
    !(await opportunityDetails.value?.requestLeave())
  )
    return false;
  detailRequestSequence += 1;
  const requestId = detailRequestSequence;
  error.value = '';
  const cachedRecord = store.getters['opportunities/getById'](Number(id));
  if (cachedRecord) {
    selectedId.value = Number(id);
    await nextTick();
    if (requestId === detailRequestSequence) detailsDialog.value?.open();
  }
  try {
    const record = await store.dispatch('opportunities/fetchRecord', {
      accountId: accountId.value,
      id,
    });
    if (requestId === detailRequestSequence && record?.id === Number(id)) {
      selectedId.value = Number(id);
    }
    await nextTick();
    if (
      requestId === detailRequestSequence &&
      accountId.value === Number(route.params.accountId) &&
      record?.id === Number(id) &&
      selected.value?.id === Number(id)
    ) {
      if (!cachedRecord) detailsDialog.value?.open();
    } else if (requestId === detailRequestSequence) selectedId.value = null;
    return (
      requestId === detailRequestSequence && selected.value?.id === Number(id)
    );
  } catch (e) {
    if (requestId === detailRequestSequence) {
      selectedId.value = null;
      error.value =
        e.response?.status === 404
          ? t('SALES_PIPELINE.NOT_FOUND')
          : t('SALES_PIPELINE.PANEL.ERROR');
      router.replace({ query: { ...route.query, opportunity: undefined } });
    }
    return false;
  }
}
async function openRouteOpportunity(id) {
  if (!id) return;
  const requestedAccountId = accountId.value;
  await store.dispatch('opportunities/setAccount', accountId.value);
  if (requestedAccountId !== accountId.value) return;
  await openOpportunity(Number(id));
}

onMounted(async () => {
  restoreFilters();
  if (route.query.stage_id) stageId.value = [Number(route.query.stage_id)];
  await loadView();
  await openRouteOpportunity(route.query.opportunity);
});
watch(accountId, async () => {
  detailRequestSequence += 1;
  abortContactSearch();
  search.value = '';
  stageId.value = [];
  hasLoaded.value = false;
  pageLoading.value = true;
  restoreFilters();
  if (route.query.stage_id) stageId.value = [Number(route.query.stage_id)];
  selectedId.value = null;
  deletingOpportunityId.value = null;
  detailsDialog.value?.close();
  boardDropPending.value = false;
  newContactId.value = '';
  newAmount.value = '';
  newAssigneeId.value = '';
  formError.value = '';
  error.value = '';
  createDialog.value?.close();
  store.dispatch('opportunities/setAccount', accountId.value);
  await loadView();
  await openRouteOpportunity(route.query.opportunity);
});
watch(
  () => route.query.stage_id,
  value => {
    stageId.value = value ? [Number(value)] : [];
  }
);
watch(tab, value => {
  clearTimeout(searchTimer);
  if (activated.value) {
    (value ? fetchBoard() : fetchList()).catch(() => {});
  }
});
watch(
  [search, stageId, assigneeId, inboxId, source, listStatus, sortOrder],
  () => {
    if (!activated.value) return;
    clearTimeout(searchTimer);
    searchTimer = setTimeout(
      () => {
        (tab.value ? fetchBoard() : fetchList()).catch(() => {});
      },
      search.value ? 300 : 0
    );
  }
);
watch(selected, value => {
  if (!value && selectedId.value) {
    const wasDeletedHere = deletingOpportunityId.value === selectedId.value;
    detailsDialog.value?.close();
    selectedId.value = null;
    if (wasDeletedHere) {
      deletingOpportunityId.value = null;
      error.value = '';
    } else {
      error.value = t('SALES_PIPELINE.NOT_FOUND');
    }
    if (route.query.opportunity) {
      router.replace({ query: { ...route.query, opportunity: undefined } });
    }
  }
});

watch(() => route.query.opportunity, openRouteOpportunity);
const loadBoardColumn = async stage => {
  await store
    .dispatch('opportunities/loadBoardColumn', {
      accountId: accountId.value,
      stageId: stage,
    })
    .catch(() => {});
};
const searchContacts = async (query = contactSearch.value, page = 1) => {
  contactSearch.value = query;
  if (page === 1) {
    contacts.value = [];
    contactHasMore.value = false;
  }
  try {
    await runContactSearch(async signal => {
      const response = query
        ? await ContactAPI.search(query, page, 'name', '', {
            perPage: 25,
            signal,
          })
        : await ContactAPI.get(page, 'name', '', 25, { signal });
      if (signal.aborted) return;
      contacts.value =
        page === 1
          ? response.data.payload
          : [...contacts.value, ...response.data.payload];
      const responseMeta = response.data.meta || {};
      contactHasMore.value = query
        ? Boolean(responseMeta.has_more)
        : Number(responseMeta.current_page || page) * 25 <
          Number(responseMeta.count || 0);
      contactPage.value = page;
    });
  } catch (e) {
    formError.value = salesErrorText(e, t);
    if (page > 1) contactHasMore.value = true;
  }
};
const startCreate = async () => {
  newContactId.value = '';
  newAmount.value = '';
  newAssigneeId.value = '';
  formError.value = '';
  await searchContacts('', 1);
  createOpen.value = true;
  createDialog.value.open();
};
const create = async () => {
  formError.value = '';
  if (!Number.isInteger(newContactId.value) || newContactId.value <= 0) {
    formError.value = t('SALES_PIPELINE.CONTACT_REQUIRED');
    return;
  }
  try {
    const opportunity = await store.dispatch('opportunities/create', {
      accountId: accountId.value,
      payload: {
        contact_id: newContactId.value,
        assignee_id: newAssigneeId.value === '' ? null : newAssigneeId.value,
        amount: newAmount.value === '' ? null : Number(newAmount.value),
      },
    });
    if (!opportunity) return;
    createDialog.value.close();
    await openOpportunity(opportunity.id);
    await (tab.value ? fetchBoard() : fetchList());
  } catch (e) {
    formError.value = salesErrorText(e, t);
    if (
      e.response?.data?.error === 'open_opportunity_exists' &&
      e.response.data.opportunity_id
    ) {
      selectedId.value = Number(e.response.data.opportunity_id);
      try {
        await store.dispatch('opportunities/fetchRecord', {
          accountId: accountId.value,
          id: selectedId.value,
        });
        createDialog.value.close();
        await detailsDialog.value.open();
      } catch (fetchError) {
        formError.value = salesErrorText(fetchError, t);
      }
    }
  }
};
const announceMove = record => {
  moveAnnouncement.value = t('SALES_PIPELINE.MOVED_ANNOUNCE', {
    name: record.contact.name,
    stage: record.stage.name,
  });
};
const handleBoardDrop = async ({
  opportunity,
  sourceStage,
  targetStage,
  reason = 'drag',
}) => {
  if (
    boardDropPending.value ||
    ui.value.isMutating ||
    sourceStage.id === targetStage.id ||
    sourceStage.kind !== 'open'
  )
    return false;
  const requestedAccountId = accountId.value;
  error.value = '';
  let transition = null;
  if (targetStage.kind === 'open') {
    transition = {
      action: 'move',
      payload: { pipeline_stage_id: targetStage.id, reason },
    };
  }
  if (transition) {
    boardDropPending.value = true;
    try {
      const moved = await store.dispatch('opportunities/transition', {
        accountId: requestedAccountId,
        id: opportunity.id,
        ...transition,
      });
      if (moved && requestedAccountId === accountId.value) {
        announceMove(moved);
        return true;
      }
    } catch {
      if (requestedAccountId === accountId.value)
        error.value = t('SALES_PIPELINE.MOVE_ERROR');
    } finally {
      if (requestedAccountId === accountId.value)
        boardDropPending.value = false;
    }
    return false;
  }
  if (!['won', 'lost'].includes(targetStage.kind)) return false;
  boardDropPending.value = true;
  try {
    if (await openOpportunity(opportunity.id)) {
      await nextTick();
      opportunityDetails.value?.requestPendingAction(
        targetStage.kind === 'won' ? 'win' : 'lose'
      );
    }
  } finally {
    if (requestedAccountId === accountId.value) boardDropPending.value = false;
  }
  return false;
};
const handleCardAction = async ({
  opportunity,
  action,
  stageId: targetId,
  afterClose,
}) => {
  if (action === 'contact') {
    router.push({
      name: 'contacts_edit',
      params: { accountId: accountId.value, contactId: opportunity.contact.id },
    });
    return;
  }
  if (action === 'move') {
    const targetStage = board.value.find(stage => stage.id === targetId);
    const moved = await handleBoardDrop({
      opportunity,
      sourceStage: opportunity.stage,
      targetStage,
      reason: 'manual',
    });
    if (moved) await pipelineBoard.value?.focusStage(targetId);
    return;
  }
  if (await openOpportunity(opportunity.id)) {
    await nextTick();
    opportunityDetails.value?.requestPendingAction(action, afterClose);
  }
};
const loadMore = async () => {
  const nextPage = meta.value.currentPage + 1;
  await store
    .dispatch('opportunities/fetchList', {
      accountId: accountId.value,
      params: { ...listParams(), page: nextPage },
      append: true,
    })
    .catch(() => {});
};
onScopeDispose(() => {
  clearTimeout(searchTimer);
  abortContactSearch();
});
</script>

<template>
  <main
    class="flex flex-col flex-1 min-w-0 h-full overflow-y-auto text-n-slate-12"
    :class="[
      tab ? 'bg-n-background' : 'bg-n-surface-1',
      selected ? 'md:pe-[23.25rem]' : '',
    ]"
  >
    <div class="p-4 md:p-6 flex flex-col gap-2 min-w-0">
      <p class="sr-only" role="status" aria-live="polite">
        {{ moveAnnouncement }}
      </p>
      <header class="flex items-center justify-between gap-2">
        <h1 class="text-xl font-semibold">{{ $t('SALES_PIPELINE.TITLE') }}</h1>
        <div class="flex items-center gap-2">
          <Button
            v-if="activated && isAdmin"
            class="shrink-0"
            intent="secondary"
            icon="i-lucide-settings-2"
            :aria-label="$t('SALES_PIPELINE.CONFIGURE_PIPELINE')"
            @click="
              router.push({
                name: 'settings_sales_pipeline',
                params: { accountId },
              })
            "
          >
            <span>{{ $t('SALES_PIPELINE.CONFIGURE_SHORT') }}</span>
          </Button>
          <Button
            v-if="activated"
            intent="primary"
            icon="i-lucide-plus"
            class="[&>span.truncate]:hidden md:[&>span.truncate]:inline"
            :label="$t('SALES_PIPELINE.NEW')"
            :aria-label="$t('SALES_PIPELINE.NEW')"
            @click="startCreate"
          />
        </div>
      </header>
      <Spinner v-if="pageLoading" class="mx-auto my-8" />
      <LoadErrorNotice
        v-if="!pageLoading && error"
        :title="errorMessage"
        :compact="hasLoaded"
        :retrying="
          ui.isFetchingPipeline || ui.isFetchingBoard || ui.isFetchingList
        "
        @retry="loadView"
      />
      <EmptyStateLayout
        v-if="!pageLoading && !error && !activated"
        :title="
          $t(
            isAdmin
              ? 'SALES_PIPELINE.ACTIVATE_TITLE'
              : 'SALES_PIPELINE.NOT_ACTIVE_TITLE'
          )
        "
        :subtitle="
          $t(
            isAdmin
              ? 'SALES_PIPELINE.ACTIVATE_DESCRIPTION'
              : 'SALES_PIPELINE.NOT_ACTIVE_DESCRIPTION'
          )
        "
        :show-backdrop="false"
        :action-perms="['administrator']"
      >
        <template #actions>
          <Button
            v-if="isAdmin"
            intent="primary"
            :label="$t('SALES_PIPELINE.CONFIGURE_PIPELINE')"
            @click="
              router.push({
                name: 'settings_sales_pipeline',
                params: { accountId },
              })
            "
          />
        </template>
      </EmptyStateLayout>
      <template v-if="activated && !pageLoading">
        <div
          class="flex min-w-0 items-start gap-2 max-md:flex-wrap"
          data-sales-toolbar
        >
          <ListToolbar
            v-model:search-query="search"
            class="flex-1"
            :class="{ 'flex-wrap': compactToolbar }"
            :compact-filters="compactToolbar"
            :search-placeholder="$t('SALES_PIPELINE.SEARCH_PLACEHOLDER')"
            :search-label="$t('SALES_PIPELINE.SEARCH')"
            :filters="toolbarFilters"
            @filter-change="changeFilter"
            @clear="clearFilters"
          >
            <template #filterExtra>
              <MenuPopover
                v-if="tab || isMobile || stackedList"
                v-model:open="sortMenuOpen"
                class="shrink-0"
                :menu-items="sortItems"
                chat-menu
                :label="$t('SALES_PIPELINE.SORT_BY')"
                panel-class="w-max"
                @action="sortOrder = $event.value"
              >
                <template #trigger="{ toggle }">
                  <Button
                    v-tooltip.bottom="{
                      content: compactToolbar
                        ? `${$t('SALES_PIPELINE.SORT_BY')}: ${$t(`SALES_PIPELINE.SORT.${sortOrder}`)}`
                        : null,
                      popperClass: CHAT_ACTION_TOOLTIP_CLASS,
                    }"
                    data-sales-sort
                    intent="secondary"
                    icon="i-lucide-arrow-down-up"
                    :label="
                      compactToolbar
                        ? ''
                        : $t(`SALES_PIPELINE.SORT.${sortOrder}`)
                    "
                    :aria-label="`${$t('SALES_PIPELINE.SORT_BY')}: ${$t(`SALES_PIPELINE.SORT.${sortOrder}`)}`"
                    aria-haspopup="menu"
                    :aria-expanded="sortMenuOpen"
                    @click="toggle"
                  />
                </template>
              </MenuPopover>
            </template>
          </ListToolbar>
          <TabBar
            class="ms-auto shrink-0"
            size="md"
            :tabs="tabs"
            :initial-active-tab="tab"
            :tab-list-label="$t('SALES_PIPELINE.VIEW')"
            @tab-changed="
              router.push({
                name: $event.value
                  ? 'sales_dashboard_board'
                  : 'sales_dashboard_index',
                params: { accountId },
              })
            "
          />
        </div>
        <Spinner
          v-if="
            (ui.isFetchingList || ui.isFetchingBoard) &&
            !board.length &&
            !rows.length
          "
          class="mx-auto my-8"
        />
        <template v-if="tab">
          <div
            v-if="
              !error && board.length && board.every(column => !column.count)
            "
            class="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-n-weak p-4"
          >
            <p class="text-sm text-n-slate-11">
              {{ $t('SALES_PIPELINE.EMPTY_BOARD') }}
            </p>
            <Button
              intent="secondary"
              :label="$t('SALES_PIPELINE.NEW')"
              @click="startCreate"
            />
          </div>
          <PipelineBoard
            ref="pipelineBoard"
            :key="accountId"
            :columns="board"
            :sort-order="sortOrder"
            :selected-id="selectedId"
            :inboxes="inboxes"
            :disabled="ui.isMutating || boardDropPending"
            :can-delete="isAdmin"
            @open="openOpportunity"
            @navigate="navigateToOpportunity"
            @action="handleCardAction"
            @load-more="loadBoardColumn"
            @drop="handleBoardDrop"
          />
        </template>
        <template v-else>
          <OpportunitiesTable
            v-if="rows.length"
            :opportunities="rows"
            :selected-id="selectedId"
            :narrow="Boolean(selected)"
            :sort-order="sortOrder"
            :show-inbox="Boolean(inboxId.length)"
            :show-status="Boolean(listStatus.length)"
            :inboxes="inboxes"
            :can-delete="isAdmin"
            :can-edit="canEdit"
            :account-id="accountId"
            :stages="stages"
            @open="openOpportunity"
            @action="handleCardAction"
            @sort="sortOrder = opportunitySortFromTable($event)"
            @layout-change="stackedList = $event"
          />
          <p
            v-if="!rows.length && !error && !ui.isFetchingList"
            class="text-sm text-n-slate-11 text-center py-8"
          >
            {{
              $t(
                hasFilters
                  ? 'SALES_PIPELINE.EMPTY'
                  : 'SALES_PIPELINE.EMPTY_START'
              )
            }}
          </p>
          <Button
            v-if="rows.length < meta.count"
            class="self-start"
            intent="secondary"
            :label="$t('SALES_PIPELINE.LOAD_MORE')"
            @click="loadMore"
          />
        </template>
      </template>
    </div>
    <Dialog
      ref="createDialog"
      :before-close="() => createLeaveGuard.requestLeave()"
      :is-loading="ui.isMutating"
      :disable-confirm-button="ui.isMutating"
      compact
      type="edit"
      :title="$t('SALES_PIPELINE.NEW')"
      :confirm-button-label="$t('SALES_PIPELINE.CREATE')"
      @close="createOpen = false"
      @confirm="create"
    >
      <fieldset
        :disabled="ui.isMutating"
        class="m-0 flex min-w-0 flex-col gap-3 border-0 p-0"
        data-create-fields
      >
        <ComboBox
          v-model="newContactId"
          chat-menu
          use-api-results
          :disabled="ui.isMutating"
          :loading="contactRequests && !contacts.length"
          :options="contactOptions"
          :display-label="newContactLabel"
          :label="$t('SALES_PIPELINE.CONTACT')"
          :search-placeholder="$t('SALES_PIPELINE.SEARCH_CONTACT')"
          @open="contactSearch && searchContacts('', 1)"
          @search="searchContacts($event, 1)"
        >
          <template v-if="contactHasMore" #footer>
            <Button
              intent="tertiary"
              class="self-start"
              :disabled="contactRequests"
              :label="$t('SALES_PIPELINE.LOAD_MORE_CONTACTS')"
              @click="searchContacts(contactSearch, contactPage + 1)"
            />
          </template>
        </ComboBox>
        <Input
          v-model="newAmount"
          type="number"
          min="0"
          max="9999999.99"
          step="0.01"
          :label="$t('SALES_PIPELINE.AMOUNT')"
          :disabled="ui.isMutating"
        />
        <OutlinedSelectField
          compact
          :options="createAgentOptions"
          :selected-item="
            createAgentOptions.find(agent => agent.id === newAssigneeId)
          "
          :placeholder="$t('SALES_PIPELINE.UNASSIGNED')"
          :label="$t('SALES_PIPELINE.OWNER')"
          has-thumbnail
          :disabled="ui.isMutating"
          @select="newAssigneeId = $event.id || ''"
        />
        <p v-if="formError" role="alert" class="text-n-ruby-11">
          {{ formError }}
        </p>
      </fieldset>
    </Dialog>
    <UnsavedChangesGuard
      ref="createLeaveGuard"
      :has-unsaved-changes="
        createOpen && Boolean(newContactId || newAmount || newAssigneeId)
      "
    />
    <SidePanel
      ref="detailsDialog"
      :before-close="() => opportunityDetails?.requestLeave()"
      :modal="false"
      full-screen-on-mobile
      :close-on-click-outside="false"
      panel-class="!inset-y-0 !end-0 !h-dvh !w-full md:!w-[23.25rem] !max-w-none !rounded-none"
      header-class="!px-3.5 !py-3 [&_h3]:!text-sm"
      content-class="!p-3.5"
      :title="selected?.contact?.name || $t('SALES_PIPELINE.SALE')"
      @close="
        selectedId = null;
        store.dispatch('opportunities/closeRecord');
        router.replace({ query: { ...route.query, opportunity: undefined } });
      "
    >
      <template #header>
        <div v-if="selected" class="flex min-w-0 items-center gap-2.5 pe-8">
          <Avatar
            :name="selected.contact.name"
            :src="selected.contact.thumbnail"
            :size="32"
            rounded-full
          />
          <div class="min-w-0">
            <h3
              class="m-0 truncate text-sm font-medium leading-4 text-n-slate-12"
            >
              {{ selected.contact.name }}
            </h3>
            <p
              v-if="!selected.stale"
              class="m-0 mt-0.5 text-xs leading-4 text-n-slate-11"
            >
              {{ $t('SALES_PIPELINE.PANEL.IN_STAGE') }}
              {{
                selected.daysInStage === 0
                  ? $t('SALES_PIPELINE.PANEL.TODAY')
                  : $t('SALES_PIPELINE.PANEL.DAYS', {
                      count: selected.daysInStage,
                    })
              }}
            </p>
          </div>
        </div>
      </template>
      <OpportunityDetails
        v-if="selected"
        ref="opportunityDetails"
        :account-id="accountId"
        :opportunity-id="selected.id"
        @transitioned="announceMove"
        @delete-started="deletingOpportunityId = $event"
        @delete-finished="
          deletingOpportunityId === $event && (deletingOpportunityId = null)
        "
        @open-contact="
          handleCardAction({ opportunity: $event, action: 'contact' })
        "
      />
    </SidePanel>
  </main>
</template>
