<script setup>
import { useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import { computed, ref } from 'vue';
import { picoSearch } from 'shared/helpers/textSearch';
import { useMapGetter } from 'dashboard/composables/store.js';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';

import Icon from 'dashboard/components-next/icon/Icon.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import EmojiIcon from 'dashboard/components-next/emoji-icon-picker/EmojiIcon.vue';
import { useSessionListState } from 'dashboard/composables/useSessionListState';

const router = useRouter();
const store = useStore();
const { t } = useI18n();
const getters = useStoreGetters();
const { isAdmin } = useAdmin();

const loading = ref({});
const searchQuery = useSessionListState('teams.search');

const teamsList = useMapGetter('teams/getTeams');

const filteredTeamsList = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return teamsList.value;
  return picoSearch(teamsList.value, query, ['name', 'description']);
});

const uiFlags = computed(() => getters['teams/getUIFlags'].value);

const deleteTeam = async ({ id }) => {
  try {
    loading.value[id] = true;
    await store.dispatch('teams/delete', id);
    useAlert(t('TEAMS_SETTINGS.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('TEAMS_SETTINGS.DELETE.API.ERROR_MESSAGE'));
  } finally {
    loading.value[id] = false;
  }
};

const showDeletePopup = ref(false);
const selectedTeam = ref({});

const openDelete = team => {
  showDeletePopup.value = true;
  selectedTeam.value = team;
};

const closeDelete = () => {
  showDeletePopup.value = false;
  selectedTeam.value = {};
};

const confirmDeletion = () => {
  deleteTeam(selectedTeam.value);
  closeDelete();
};

const columns = computed(() => [
  { key: 'name', label: t('TEAMS_SETTINGS.LIST.NAME'), class: 'w-2/5' },
  { key: 'description', label: t('TEAMS_SETTINGS.LIST.DESCRIPTION') },
]);

const openTeam = team =>
  router.push({ name: 'settings_teams_edit', params: { teamId: team.id } });

const getTeamActions = team =>
  isAdmin.value
    ? [
        {
          action: 'edit',
          label: t('TEAMS_SETTINGS.LIST.EDIT_TEAM'),
          icon: 'i-lucide-pencil',
        },
        {
          action: 'delete',
          label: t('TEAMS_SETTINGS.DELETE.BUTTON_TEXT'),
          icon: 'i-lucide-trash-2',
          disabled: !!loading.value[team.id],
        },
      ]
    : [];

const handleTeamAction = ({ row, action }) => {
  if (action === 'edit') openTeam(row);
  if (action === 'delete') openDelete(row);
};

const deleteConfirmText = computed(
  () => `${t('TEAMS_SETTINGS.DELETE.CONFIRM.YES')} ${selectedTeam.value.name}`
);

const deleteRejectText = computed(() => t('TEAMS_SETTINGS.DELETE.CONFIRM.NO'));

const confirmDeleteTitle = computed(() =>
  t('TEAMS_SETTINGS.DELETE.CONFIRM.TITLE', {
    teamName: selectedTeam.value.name,
  })
);

const confirmPlaceHolderText = computed(() =>
  t('TEAMS_SETTINGS.DELETE.CONFIRM.PLACE_HOLDER', {
    teamName: selectedTeam.value.name,
  })
);
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching && !teamsList.length"
    :no-records-found="!teamsList.length"
    :no-records-message="$t('TEAMS_SETTINGS.LIST.404')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="$t('TEAMS_SETTINGS.HEADER')"
        :description="$t('TEAMS_SETTINGS.DESCRIPTION')"
        :link-text="$t('TEAMS_SETTINGS.LEARN_MORE')"
        :search-placeholder="$t('TEAMS_SETTINGS.SEARCH_PLACEHOLDER')"
        feature-name="team_management"
      >
        <template v-if="teamsList?.length" #count>
          <span class="text-body-main text-n-slate-11">
            {{ $t('TEAMS_SETTINGS.COUNT', { n: teamsList.length }) }}
          </span>
        </template>
        <template #actions>
          <router-link v-if="isAdmin" :to="{ name: 'settings_teams_new' }">
            <Button :label="$t('TEAMS_SETTINGS.NEW_TEAM')" size="sm" />
          </router-link>
        </template>
      </BaseSettingsHeader>
    </template>
    <template #loading>
      <CompactTable
        is-loading
        :label="$t('TEAMS_SETTINGS.HEADER')"
        :columns="columns"
        :row-actions="getTeamActions"
      />
    </template>
    <template #body>
      <span
        v-if="!filteredTeamsList.length && searchQuery"
        class="flex-1 flex items-center justify-center py-20 text-center text-body-main !text-base text-n-slate-11"
      >
        {{ $t('TEAMS_SETTINGS.NO_RESULTS') }}
      </span>

      <CompactTable
        v-else
        :label="$t('TEAMS_SETTINGS.HEADER')"
        :columns="columns"
        :rows="filteredTeamsList"
        :clickable="isAdmin"
        :row-actions="getTeamActions"
        @row-click="openTeam"
        @action="handleTeamAction"
      >
        <template #leading="{ row: team, size }">
          <span
            class="grid place-items-center rounded-lg bg-n-alpha-2"
            :class="size > 24 ? 'size-8' : 'size-6'"
          >
            <EmojiIcon
              v-if="team.icon"
              :value="team.icon"
              :color="team.icon_color"
              class="size-3.5"
            />
            <Icon
              v-else
              icon="i-lucide-users-round"
              class="size-3.5 text-n-slate-11"
            />
          </span>
        </template>
        <template #meta="{ row: team }">{{ team.description }}</template>
      </CompactTable>
    </template>
    <woot-confirm-delete-modal
      v-if="showDeletePopup"
      v-model:show="showDeletePopup"
      :title="confirmDeleteTitle"
      :message="$t('TEAMS_SETTINGS.DELETE.CONFIRM.MESSAGE')"
      :confirm-text="deleteConfirmText"
      :reject-text="deleteRejectText"
      :confirm-value="selectedTeam.name"
      :confirm-place-holder-text="confirmPlaceHolderText"
      @on-confirm="confirmDeletion"
      @on-close="closeDelete"
    />
  </SettingsLayout>
</template>
