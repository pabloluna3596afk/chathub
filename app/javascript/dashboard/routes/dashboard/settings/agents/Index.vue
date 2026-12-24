<script setup>
import { useAlert } from 'dashboard/composables';
import { computed, onMounted, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import Avatar from 'next/avatar/Avatar.vue';
import { useI18n } from 'vue-i18n';
import { picoSearch } from '@chatwoot/pico-search';
import {
  useStoreGetters,
  useStore,
  useMapGetter,
} from 'dashboard/composables/store';
import { getHelpUrlForFeature } from 'dashboard/helper/featureHelper';

import AddAgent from './AddAgent.vue';
import EditAgent from './EditAgent.vue';
import PageLayout from 'dashboard/components-next/page/PageLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import CustomBrandPolicyWrapper from 'dashboard/components/CustomBrandPolicyWrapper.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import InfoChip from 'dashboard/components-next/ListCard/InfoChip.vue';

const AVAILABILITY_CLASSES = {
  online: 'bg-n-teal-10',
  busy: 'bg-n-amber-10',
  offline: 'bg-n-slate-9',
};

const getters = useStoreGetters();
const store = useStore();
const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const { currentAccount } = useAccount();
const agentLimits = computed(() => currentAccount.value?.limits?.agents);

const loading = ref({});
const showAddPopup = ref(false);
const showDeletePopup = ref(false);
const showEditPopup = ref(false);
const agentAPI = ref({ message: '' });
const currentAgent = ref({});
const searchQuery = ref('');

const deleteConfirmText = computed(
  () => `${t('AGENT_MGMT.DELETE.CONFIRM.YES')} ${currentAgent.value.name}`
);
const deleteRejectText = computed(() => {
  return `${t('AGENT_MGMT.DELETE.CONFIRM.NO')} ${currentAgent.value.name}`;
});
const deleteMessage = computed(() => {
  return ` ${currentAgent.value.name}?`;
});

const agentList = computed(() => getters['agents/getAgents'].value);

const filteredAgentList = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return agentList.value;
  return picoSearch(agentList.value, query, ['name', 'email']);
});

const uiFlags = computed(() => getters['agents/getUIFlags'].value);
const currentUserId = computed(() => getters.getCurrentUserID.value);
const customRoles = useMapGetter('customRole/getCustomRoles');
const helpUrl = getHelpUrlForFeature('agents');

onMounted(() => {
  store.dispatch('agents/get');
  store.dispatch('customRole/getCustomRole');
  store.dispatch('accounts/limits');
  if (route.query.invite === 'true') {
    showAddPopup.value = true;
  }
});

const findCustomRole = agent =>
  customRoles.value.find(role => role.id === agent.custom_role_id);

const getAgentRoleName = agent => {
  if (!agent.custom_role_id) {
    return t(`AGENT_MGMT.AGENT_TYPES.${agent.role.toUpperCase()}`);
  }
  const customRole = findCustomRole(agent);
  return customRole ? customRole.name : '';
};

const getAgentRolePermissions = agent => {
  if (!agent.custom_role_id) {
    return [];
  }
  const customRole = findCustomRole(agent);
  return customRole?.permissions || [];
};

const getAgentRoleDescription = agent =>
  [
    getAgentRoleName(agent),
    ...getAgentRolePermissions(agent).map(permission =>
      t(`CUSTOM_ROLE.PERMISSIONS.${permission.toUpperCase()}`)
    ),
  ].join(', ');

const verifiedAdministrators = computed(() => {
  return agentList.value.filter(
    agent => agent.role === 'administrator' && agent.confirmed
  );
});

const showEditAction = agent => {
  return currentUserId.value !== agent.id;
};

const showDeleteAction = agent => {
  if (currentUserId.value === agent.id) {
    return false;
  }

  if (!agent.confirmed) {
    return true;
  }

  if (agent.role === 'administrator') {
    return verifiedAdministrators.value.length !== 1;
  }
  return true;
};

const showAlertMessage = message => {
  loading.value[currentAgent.value.id] = false;
  currentAgent.value = {};
  agentAPI.value.message = message;
  useAlert(message);
};

const openAddPopup = () => {
  showAddPopup.value = true;
};
const hideAddPopup = () => {
  showAddPopup.value = false;
  if (route.query.invite === 'true') {
    const { invite, ...query } = route.query;
    router.replace({ query });
  }
};

const openEditPopup = agent => {
  showEditPopup.value = true;
  currentAgent.value = agent;
};
const hideEditPopup = () => {
  showEditPopup.value = false;
};

const openDeletePopup = agent => {
  showDeletePopup.value = true;
  currentAgent.value = agent;
};
const closeDeletePopup = () => {
  showDeletePopup.value = false;
};

const getAgentMenuItems = agent => [
  ...(showEditAction(agent)
    ? [
        {
          action: 'edit',
          label: t('AGENT_MGMT.EDIT.BUTTON_TEXT'),
          icon: 'i-lucide-pencil',
          disabled: !!loading.value[agent.id],
        },
      ]
    : []),
  ...(showDeleteAction(agent)
    ? [
        {
          action: 'delete',
          label: t('AGENT_MGMT.DELETE.BUTTON_TEXT'),
          icon: 'i-lucide-trash-2',
          disabled: !!loading.value[agent.id],
        },
      ]
    : []),
];

const columns = computed(() => [
  { key: 'name', label: t('AGENT_MGMT.LIST.NAME'), class: 'w-[30%]' },
  { key: 'email', label: t('AGENT_MGMT.LIST.EMAIL') },
  { key: 'role', label: t('AGENT_MGMT.LIST.ROLE'), class: 'w-[18%]' },
  { key: 'status', label: t('AGENT_MGMT.LIST.STATUS'), class: 'w-[20%]' },
]);

const availabilityLabel = agent =>
  t(
    `PROFILE_SETTINGS.FORM.AVAILABILITY.STATUS.${agent.availability_status.toUpperCase()}`
  );

const handleAgentAction = ({ row: agent, action }) => {
  if (action === 'edit') openEditPopup(agent);
  if (action === 'delete') openDeletePopup(agent);
};

const deleteAgent = async id => {
  try {
    await store.dispatch('agents/delete', id);
    store.dispatch('accounts/limits');
    showAlertMessage(t('AGENT_MGMT.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    showAlertMessage(t('AGENT_MGMT.DELETE.API.ERROR_MESSAGE'));
  }
};
const confirmDeletion = () => {
  loading.value[currentAgent.value.id] = true;
  closeDeletePopup();
  deleteAgent(currentAgent.value.id);
};
</script>

<template>
  <PageLayout
    width="settings"
    :title="$t('AGENT_MGMT.HEADER')"
    :description="$t('AGENT_MGMT.DESCRIPTION')"
  >
    <template #moreInfo>
      <CustomBrandPolicyWrapper :show-on-custom-branded-instance="false">
        <a
          v-if="helpUrl"
          :href="helpUrl"
          target="_blank"
          rel="noopener noreferrer"
          class="mb-2 hidden w-fit items-center gap-1 text-sm font-medium text-n-blue-11 hover:underline sm:inline-flex"
        >
          {{ $t('AGENT_MGMT.LEARN_MORE') }}
          <Icon
            icon="i-lucide-chevron-right"
            class="size-4 shrink-0 text-n-blue-11"
          />
        </a>
      </CustomBrandPolicyWrapper>
    </template>
    <template #toolbar>
      <p
        v-if="agentLimits"
        class="w-full m-0 text-sm text-n-slate-11"
        role="status"
      >
        {{
          $t('AGENT_MGMT.CAPACITY', {
            used: agentLimits.consumed,
            limit: agentLimits.allowed,
          })
        }}
      </p>
      <div class="flex min-w-0 w-full flex-wrap items-center gap-3 sm:w-auto">
        <SearchInput
          v-model="searchQuery"
          :placeholder="$t('AGENT_MGMT.SEARCH_PLACEHOLDER')"
          class="w-full sm:w-56"
          size="sm"
        />
      </div>
      <div
        class="flex min-w-0 max-w-full flex-row-reverse flex-wrap items-center gap-3 sm:flex-row [&>button]:!h-auto [&>button]:min-h-8 [&>button]:py-1.5 [&>button>span]:whitespace-normal [&>button>span]:break-words"
      >
        <template v-if="agentList?.length">
          <span class="text-body-main text-n-slate-11">
            {{ $t('AGENT_MGMT.COUNT', { n: agentList.length }) }}
          </span>
        </template>
        <div
          v-if="agentList?.length"
          class="hidden h-3 w-px shrink-0 rounded-lg bg-n-weak sm:block sm:ms-1 sm:me-2"
        />
        <Button
          :label="$t('AGENT_MGMT.HEADER_BTN_TXT')"
          size="sm"
          @click="openAddPopup"
        />
      </div>
    </template>
    <template #default>
      <CompactTable
        v-if="uiFlags.isFetching && !agentList.length"
        is-loading
        :label="$t('AGENT_MGMT.HEADER')"
        :columns="columns"
        :row-actions="getAgentMenuItems"
      />
      <p
        v-else-if="!agentList.length"
        class="flex flex-1 items-center justify-center py-20 text-base text-n-slate-12"
      >
        {{ $t('AGENT_MGMT.LIST.404') }}
      </p>
      <template v-else>
        <span
          v-if="!filteredAgentList.length && searchQuery"
          class="flex-1 flex items-center justify-center py-20 text-center text-body-main !text-base text-n-slate-11"
        >
          {{ $t('AGENT_MGMT.NO_RESULTS') }}
        </span>
        <CompactTable
          v-else
          :label="$t('AGENT_MGMT.HEADER')"
          :columns="columns"
          :rows="filteredAgentList"
          :row-actions="getAgentMenuItems"
          @action="handleAgentAction"
        >
          <template #leading="{ row: agent, size }">
            <Avatar :src="agent.thumbnail" :name="agent.name" :size="size">
              <template #badge>
                <span
                  :data-tip="availabilityLabel(agent)"
                  class="absolute -bottom-0.5 -end-0.5 z-20 size-2.5 rounded-full ring-2 ring-n-surface-1"
                  :class="AVAILABILITY_CLASSES[agent.availability_status]"
                  data-agent-availability
                >
                  <span class="sr-only">{{ availabilityLabel(agent) }}</span>
                </span>
              </template>
            </Avatar>
          </template>
          <template #cell-role="{ row: agent }">
            <span
              class="block truncate"
              :data-tip="
                getAgentRolePermissions(agent).length
                  ? getAgentRoleDescription(agent)
                  : undefined
              "
            >
              {{ getAgentRoleName(agent) }}
            </span>
          </template>
          <template #cell-status="{ row: agent }">
            <span v-if="agent.confirmed" class="block truncate">
              {{ $t('AGENT_MGMT.LIST.VERIFIED') }}
            </span>
            <InfoChip v-else tone="warning" class="max-w-full">
              <span class="truncate">
                {{ $t('AGENT_MGMT.LIST.VERIFICATION_PENDING') }}
              </span>
            </InfoChip>
          </template>
          <template #meta="{ row: agent }">{{ agent.email }}</template>
          <template #trailing="{ row: agent }">
            <InfoChip v-if="!agent.confirmed" tone="warning">
              {{ $t('AGENT_MGMT.LIST.VERIFICATION_PENDING') }}
            </InfoChip>
            <template v-else>{{ getAgentRoleName(agent) }}</template>
          </template>
        </CompactTable>
      </template>

      <woot-modal v-model:show="showAddPopup" :on-close="hideAddPopup">
        <AddAgent @close="hideAddPopup" />
      </woot-modal>

      <woot-modal v-model:show="showEditPopup" :on-close="hideEditPopup">
        <EditAgent
          v-if="showEditPopup"
          :id="currentAgent.id"
          :name="currentAgent.name"
          :provider="currentAgent.provider"
          :type="currentAgent.role"
          :email="currentAgent.email"
          :availability="currentAgent.availability_status"
          :custom-role-id="currentAgent.custom_role_id"
          @close="hideEditPopup"
        />
      </woot-modal>

      <woot-delete-modal
        v-model:show="showDeletePopup"
        :on-close="closeDeletePopup"
        :on-confirm="confirmDeletion"
        :title="$t('AGENT_MGMT.DELETE.CONFIRM.TITLE')"
        :message="$t('AGENT_MGMT.DELETE.CONFIRM.MESSAGE')"
        :message-value="deleteMessage"
        :confirm-text="deleteConfirmText"
        :reject-text="deleteRejectText"
      />
    </template>
  </PageLayout>
</template>
