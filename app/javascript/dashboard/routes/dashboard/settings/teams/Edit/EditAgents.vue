<script>
import { mapGetters } from 'vuex';
import { getCurrentInstance } from 'vue';
import { useFormSave } from 'dashboard/composables/useFormSave';
import router from '../../../../index';
import { useAlert } from 'dashboard/composables';
import { useVuelidate } from '@vuelidate/core';

import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PageHeader from '../../SettingsSubPageHeader.vue';
import AgentSelector from '../AgentSelector.vue';

export default {
  components: {
    Spinner,
    PageHeader,
    AgentSelector,
  },
  validations: {
    selectedAgents: {
      isEmpty() {
        return !!this.selectedAgents.length;
      },
    },
  },
  setup() {
    const vm = getCurrentInstance().proxy;
    const formSave = useFormSave({
      initiallyReady: false,
      read: () => [...vm.selectedAgents].sort((a, b) => a - b),
      restore: saved => {
        vm.selectedAgents = saved;
      },
      persist: () => vm.addAgents(),
      afterSave: () => vm.finishEdit(),
      label: () =>
        vm.$t('TEAMS_SETTINGS.EDIT_FLOW.AGENTS.TITLE', {
          teamName: vm.currentTeam.name,
        }),
      errorMessage: () => vm.$t('TEAMS_SETTINGS.TEAM_FORM.ERROR_MESSAGE'),
    });
    return { v$: useVuelidate(), formSave };
  },
  data() {
    return {
      selectedAgents: [],
      isCreating: false,
    };
  },

  computed: {
    ...mapGetters({
      agentList: 'agents/getAgents',
      uiFlags: 'teamMembers/getUIFlags',
    }),

    teamId() {
      return this.$route.params.teamId;
    },
    headerTitle() {
      return this.$t('TEAMS_SETTINGS.EDIT_FLOW.AGENTS.TITLE', {
        teamName: this.currentTeam.name,
      });
    },
    currentTeam() {
      return this.$store.getters['teams/getTeam'](this.teamId);
    },
    teamMembers() {
      return this.$store.getters['teamMembers/getTeamMembers'](this.teamId);
    },
    showAgentsList() {
      const { id } = this.currentTeam;
      return id && !this.uiFlags.isFetching;
    },
  },

  async mounted() {
    const { teamId } = this.$route.params;
    this.$store.dispatch('agents/get');
    try {
      await this.$store.dispatch('teamMembers/get', {
        teamId,
      });
      const members = this.teamMembers.map(item => item.id);
      this.updateSelectedAgents(members);
    } catch {
      this.updateSelectedAgents([]);
    }
    this.formSave.accept();
  },

  methods: {
    finishEdit() {
      return router.replace({
        name: 'settings_teams_edit_finish',
        params: { page: 'edit', teamId: this.teamId },
      });
    },
    updateSelectedAgents(newAgentList) {
      this.v$.selectedAgents.$touch();
      this.selectedAgents = [...newAgentList];
    },
    async addAgents() {
      if (!(await this.v$.$validate())) return false;
      this.isCreating = true;
      const { teamId, selectedAgents } = this;

      try {
        await this.$store.dispatch('teamMembers/update', {
          teamId,
          agentsList: selectedAgents,
        });
        this.$store.dispatch('teams/get');
        return true;
      } catch (error) {
        useAlert(error.message);
        return false;
      } finally {
        this.isCreating = false;
      }
    },
  },
};
</script>

<template>
  <div class="w-full">
    <form class="flex flex-col gap-4 mx-0" @submit.prevent="formSave.save">
      <PageHeader
        :header-title="headerTitle"
        :header-content="$t('TEAMS_SETTINGS.EDIT_FLOW.AGENTS.DESC')"
      />

      <div class="w-full h-full">
        <div v-if="v$.selectedAgents.$error">
          <p class="error-message pb-2">
            {{ $t('TEAMS_SETTINGS.ADD.AGENT_VALIDATION_ERROR') }}
          </p>
        </div>
        <AgentSelector
          v-if="showAgentsList"
          hide-submit
          :agent-list="agentList"
          :selected-agents="selectedAgents"
          :update-selected-agents="updateSelectedAgents"
          :is-working="isCreating"
          :submit-button-text="
            $t('TEAMS_SETTINGS.EDIT_FLOW.AGENTS.BUTTON_TEXT')
          "
        />
        <div v-else class="flex items-center justify-center py-6">
          <Spinner class="text-n-blue-11" />
        </div>
      </div>
    </form>
  </div>
</template>
