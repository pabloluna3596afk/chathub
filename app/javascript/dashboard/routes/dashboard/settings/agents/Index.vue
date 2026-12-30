<script setup>
import { useAlert } from 'dashboard/composables';
import { computed, onMounted, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import Avatar from 'next/avatar/Avatar.vue';
import { useI18n } from 'vue-i18n';
import {
  useStoreGetters,
  useStore,
  useMapGetter,
} from 'dashboard/composables/store';
import { getHelpUrlForFeature } from 'dashboard/helper/featureHelper';

import AddAgent from './AddAgent.vue';
import EditAgent from './EditAgent.vue';
import PageLayout from 'dashboard/components-next/page/PageLayout.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import CustomBrandPolicyWrapper from 'dashboard/components/CustomBrandPolicyWrapper.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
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
  {
    key: 'name',
    sortKey: 'name',
    label: t('AGENT_MGMT.LIST.NAME'),
    priority: 'essential',
    minWidth: 14,
    name: true,
  },
  {
    key: 'email',
    sortKey: 'email',
    label: t('AGENT_MGMT.LIST.EMAIL'),
    priority: 'useful',
    minWidth: 12,
    maxWidth: 16,
    name: true,
    subtitle: true,
  },
  {
    key: 'role',
    cardValueVisible: agent => agent.confirmed,
    sortKey: 'role',
    value: getAgentRoleName,
    label: t('AGENT_MGMT.LIST.ROLE'),
    filter: {
      value: getAgentRoleName,
      options: [...new Set(agentList.value.map(getAgentRoleName))].map(
        value => ({
          value,
          label: value,
        })
      ),
    },
    priority: 'essential',
    minWidth: 8,
    maxWidth: 16,
    name: true,
  },
  {
    key: 'status',
    cardValueVisible: agent => !agent.confirmed,
    sortKey: 'status',
    value: row =>
      t(
        row.confirmed
          ? 'AGENT_MGMT.LIST.VERIFIED'
          : 'AGENT_MGMT.LIST.VERIFICATION_PENDING'
      ),
    label: t('AGENT_MGMT.LIST.STATUS'),
    filter: {
      value: row => row.confirmed,
      options: [
        { value: true, label: t('AGENT_MGMT.LIST.VERIFIED') },
        { value: false, label: t('AGENT_MGMT.LIST.VERIFICATION_PENDING') },
      ],
    },
    priority: 'useful',
    minWidth: 10,
    maxWidth: 16,
  },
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
          class="mb-2 hidden w-fit items-center gap-1 text-sm ui-link sm:inline-flex"
        >
          {{ $t('AGENT_MGMT.LEARN_MORE') }}
          <Icon
            icon="i-lucide-chevron-right"
            class="size-4 shrink-0 text-n-blue-11"
          />
        </a>
      </CustomBrandPolicyWrapper>
    </template>
    <template #actions>
      <SettingsHeaderAction
        :label="$t('AGENT_MGMT.HEADER_BTN_TXT')"
        @click="openAddPopup"
      />
    </template>
    <template #default>
      <p v-if="agentLimits" class="m-0 text-sm text-n-slate-11" role="status">
        {{
          $t('AGENT_MGMT.CAPACITY', {
            used: agentLimits.consumed,
            limit: agentLimits.allowed,
          })
        }}
      </p>
      <ListTable
        :count-label="count => t('AGENT_MGMT.COUNT', { n: count })"
        :label="$t('AGENT_MGMT.HEADER')"
        :search-placeholder="$t('AGENT_MGMT.SEARCH_PLACEHOLDER')"
        :total-label="$t('AGENT_MGMT.COUNT', { n: agentList.length })"
        :empty-message="$t('AGENT_MGMT.LIST.404')"
        :is-loading="uiFlags.isFetching && !agentList.length"
        :columns="columns"
        :rows="agentList"
        :row-actions="getAgentMenuItems"
        @action="handleAgentAction"
      >
        <template #leading="{ row: agent, size }">
          <Avatar
            :src="agent.thumbnail"
            :name="agent.name"
            :size="size"
            rounded-full
          >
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
      </ListTable>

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
