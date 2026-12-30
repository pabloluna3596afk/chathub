<script setup>
import { ref, computed } from 'vue';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useVuelidate } from '@vuelidate/core';
import { required, email } from '@vuelidate/validators';
import Button from 'dashboard/components-next/button/Button.vue';
import { useAccount } from 'dashboard/composables/useAccount';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';

const emit = defineEmits(['close']);

const store = useStore();
const { t } = useI18n();
const { currentAccount } = useAccount();
const agentLimits = computed(() => currentAccount.value?.limits?.agents);
const limitReached = computed(
  () =>
    agentLimits.value && agentLimits.value.consumed >= agentLimits.value.allowed
);
const accountFlags = useMapGetter('accounts/getUIFlags');
const invitationError = ref('');

const agentName = ref('');
const agentEmail = ref('');
const selectedRoleId = ref('agent');

const rules = {
  agentName: { required },
  agentEmail: { required, email },
  selectedRoleId: { required },
};

const v$ = useVuelidate(rules, {
  agentName,
  agentEmail,
  selectedRoleId,
});

const uiFlags = useMapGetter('agents/getUIFlags');
const getCustomRoles = useMapGetter('customRole/getCustomRoles');

const roles = computed(() => {
  const defaultRoles = [
    {
      id: 'administrator',
      name: 'administrator',
      label: t('AGENT_MGMT.AGENT_TYPES.ADMINISTRATOR'),
    },
    {
      id: 'agent',
      name: 'agent',
      label: t('AGENT_MGMT.AGENT_TYPES.AGENT'),
    },
  ];

  const customRoles = getCustomRoles.value.map(role => ({
    id: role.id,
    name: `custom_${role.id}`,
    label: role.name,
  }));

  return [...defaultRoles, ...customRoles];
});

const roleOptions = computed(() =>
  roles.value.map(({ id, label }) => ({ value: id, label }))
);

const selectedRole = computed(() =>
  roles.value.find(
    role =>
      role.id === selectedRoleId.value || role.name === selectedRoleId.value
  )
);

const addAgent = async () => {
  if (limitReached.value || uiFlags.value.isCreating) return;
  v$.value.$touch();
  if (v$.value.$invalid) return;

  invitationError.value = '';
  try {
    const payload = {
      name: agentName.value,
      email: agentEmail.value,
    };

    if (selectedRole.value.name.startsWith('custom_')) {
      payload.custom_role_id = selectedRole.value.id;
    } else {
      payload.role = selectedRole.value.name;
    }

    await store.dispatch('agents/create', payload);
    store.dispatch('accounts/limits');
    useAlert(t('AGENT_MGMT.ADD.API.SUCCESS_MESSAGE'));
    emit('close');
  } catch (error) {
    const {
      response: {
        data: {
          error: errorResponse = '',
          attributes: attributes = [],
          message: attrError = '',
        } = {},
      } = {},
    } = error;

    let errorMessage = '';
    if (error?.response?.status === 422 && !attributes.includes('base')) {
      errorMessage = t('AGENT_MGMT.ADD.API.EXIST_MESSAGE');
    } else {
      errorMessage = t('AGENT_MGMT.ADD.API.ERROR_MESSAGE');
    }
    invitationError.value =
      error?.response?.status === 402
        ? t('AGENT_MGMT.LIMIT_REACHED')
        : errorResponse || attrError || errorMessage;
    useAlert(invitationError.value);
    if (error?.response?.status === 402) store.dispatch('accounts/limits');
  }
};
</script>

<template>
  <div v-overlay-scrollbar class="flex flex-col h-auto overflow-auto">
    <woot-modal-header
      :header-title="$t('AGENT_MGMT.ADD.TITLE')"
      :header-content="$t('AGENT_MGMT.ADD.DESC')"
    />
    <p
      v-if="agentLimits"
      class="px-8 mt-4 text-sm text-n-slate-11"
      role="status"
    >
      {{
        $t('AGENT_MGMT.CAPACITY', {
          used: agentLimits.consumed,
          limit: agentLimits.allowed,
        })
      }}
    </p>
    <p
      v-if="limitReached && !invitationError"
      class="px-8 text-sm text-n-slate-12"
      role="status"
    >
      {{ $t('AGENT_MGMT.LIMIT_REACHED') }}
    </p>
    <p v-if="invitationError" class="px-8 text-sm text-n-ruby-11" role="alert">
      {{ invitationError }}
    </p>
    <form class="flex flex-col items-start w-full" @submit.prevent="addAgent">
      <fieldset
        :disabled="limitReached || accountFlags.isFetchingLimits"
        class="w-full min-w-0"
      >
        <div class="w-full">
          <label :class="{ error: v$.agentName.$error }">
            {{ $t('AGENT_MGMT.ADD.FORM.NAME.LABEL') }}
            <input
              v-model="agentName"
              type="text"
              :placeholder="$t('AGENT_MGMT.ADD.FORM.NAME.PLACEHOLDER')"
              @input="v$.agentName.$touch"
            />
          </label>
        </div>

        <div class="w-full">
          <label :class="{ error: v$.selectedRoleId.$error }">
            {{ $t('AGENT_MGMT.ADD.FORM.AGENT_TYPE.LABEL') }}
            <ComboBox
              v-model="selectedRoleId"
              chat-menu
              :allow-deselect="false"
              class="mb-4"
              :options="roleOptions"
              :aria-label="$t('AGENT_MGMT.ADD.FORM.AGENT_TYPE.LABEL')"
              :has-error="v$.selectedRoleId.$error"
              @update:model-value="v$.selectedRoleId.$touch"
            />
            <span v-if="v$.selectedRoleId.$error" class="message">
              {{ $t('AGENT_MGMT.ADD.FORM.AGENT_TYPE.ERROR') }}
            </span>
          </label>
        </div>

        <div class="w-full">
          <label :class="{ error: v$.agentEmail.$error }">
            {{ $t('AGENT_MGMT.ADD.FORM.EMAIL.LABEL') }}
            <input
              id="new-agent-email"
              v-model="agentEmail"
              type="email"
              :aria-invalid="v$.agentEmail.$error"
              :aria-describedby="
                v$.agentEmail.$error ? 'new-agent-email-error' : undefined
              "
              :placeholder="$t('AGENT_MGMT.ADD.FORM.EMAIL.PLACEHOLDER')"
              @input="v$.agentEmail.$touch"
              @blur="v$.agentEmail.$touch"
            />
            <span
              v-if="v$.agentEmail.$error"
              id="new-agent-email-error"
              class="message"
              role="alert"
            >
              {{ $t('AGENT_MGMT.ADD.FORM.EMAIL.ERROR') }}
            </span>
          </label>
        </div>
      </fieldset>
      <div class="flex flex-row justify-end w-full gap-2 px-0 py-2">
        <Button
          faded
          slate
          type="reset"
          :label="$t('AGENT_MGMT.ADD.CANCEL_BUTTON_TEXT')"
          @click.prevent="emit('close')"
        />
        <Button
          type="submit"
          :label="$t('AGENT_MGMT.ADD.FORM.SUBMIT')"
          intent="primary"
          :disabled="
            v$.$invalid ||
            uiFlags.isCreating ||
            limitReached ||
            accountFlags.isFetchingLimits
          "
          :is-loading="uiFlags.isCreating"
        />
      </div>
    </form>
  </div>
</template>
