<script setup>
import { ref, reactive, computed, onMounted, watch } from 'vue';
import { useStore } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import { useVuelidate } from '@vuelidate/core';
import { required, minLength } from '@vuelidate/validators';
import { useAlert } from 'dashboard/composables';
import {
  AVAILABLE_CUSTOM_ROLE_PERMISSIONS,
  MANAGE_ALL_CONVERSATION_PERMISSIONS,
  CONVERSATION_UNASSIGNED_PERMISSIONS,
  CONVERSATION_PARTICIPATING_PERMISSIONS,
} from 'dashboard/constants/permissions.js';

import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import { useAccount } from 'dashboard/composables/useAccount';
import {
  roleContactVisibility,
  roleContactExport,
} from 'dashboard/helper/contactPermissions';

const props = defineProps({
  mode: {
    type: String,
    default: 'add',
    validator: value => ['add', 'edit'].includes(value),
  },
  selectedRole: {
    type: Object,
    default: () => ({}),
  },
});

const emit = defineEmits(['close']);

const store = useStore();
const { t } = useI18n();
const { currentAccount, updateAccount, isCloudFeatureEnabled } = useAccount();
const isBasicRole = computed(() => props.selectedRole?.id === 'agent');
const contactVisibility = ref('none');
const contactExport = ref(false);
const contactSettingsChanged = ref(false);
const contactSelect = ref(null);
const displayedPermissions = AVAILABLE_CUSTOM_ROLE_PERMISSIONS.filter(
  permission => permission !== 'contact_manage'
);
const exportInPlan = computed(() =>
  isCloudFeatureEnabled('customer_data_export')
);
const visibilityOptions = computed(() => [
  ...(!isBasicRole.value
    ? [{ value: 'none', label: t('CUSTOM_ROLE.CONTACT_ACCESS.NONE') }]
    : []),
  { value: 'all', label: t('CUSTOM_ROLE.CONTACT_ACCESS.ALL') },
  { value: 'inbox', label: t('CUSTOM_ROLE.CONTACT_ACCESS.INBOX') },
]);

const name = ref('');
const description = ref('');
const selectedPermissions = ref([]);
const legacyRestricted = computed(
  () =>
    props.selectedRole?.permissions?.includes('contact_manage') &&
    contactSettingsChanged.value &&
    !selectedPermissions.value.includes('contact_manage')
);

const nameInput = ref(null);

const addCustomRole = reactive({
  showLoading: false,
  message: '',
});

const rules = computed(() => ({
  name: { required, minLength: minLength(2) },
  description: { required },
  selectedPermissions: {
    required: value => value.length > 0 || contactVisibility.value !== 'none',
  },
}));

const v$ = useVuelidate(rules, { name, description, selectedPermissions });

const resetForm = () => {
  name.value = '';
  description.value = '';
  selectedPermissions.value = [];
  v$.value.$reset();
};

const populateEditForm = () => {
  name.value = props.selectedRole.name || '';
  description.value = props.selectedRole.description || '';
  selectedPermissions.value = [...(props.selectedRole.permissions || [])];
  contactVisibility.value = isBasicRole.value
    ? currentAccount.value.settings.agent_contact_visibility
    : roleContactVisibility(selectedPermissions.value);
  contactExport.value = isBasicRole.value
    ? currentAccount.value.settings.agent_contact_export
    : roleContactExport(selectedPermissions.value);
};

watch(
  selectedPermissions,
  (newValue, oldValue) => {
    // Check if manage all conversation permission is added or removed
    const hasAddedManageAllConversation =
      newValue.includes(MANAGE_ALL_CONVERSATION_PERMISSIONS) &&
      !oldValue.includes(MANAGE_ALL_CONVERSATION_PERMISSIONS);
    const hasRemovedManageAllConversation =
      oldValue.includes(MANAGE_ALL_CONVERSATION_PERMISSIONS) &&
      !newValue.includes(MANAGE_ALL_CONVERSATION_PERMISSIONS);

    if (hasAddedManageAllConversation) {
      // If manage all conversation permission is added,
      // then add unassigned and participating permissions automatically
      selectedPermissions.value = [
        ...new Set([
          ...selectedPermissions.value,
          CONVERSATION_UNASSIGNED_PERMISSIONS,
          CONVERSATION_PARTICIPATING_PERMISSIONS,
        ]),
      ];
    } else if (hasRemovedManageAllConversation) {
      // If manage all conversation permission is removed,
      // then only remove manage all conversation permission
      selectedPermissions.value = selectedPermissions.value.filter(
        p => p !== MANAGE_ALL_CONVERSATION_PERMISSIONS
      );
    }
  },
  { deep: true }
);

const restrictLegacyPermission = () => {
  contactSettingsChanged.value = true;
  if (contactVisibility.value !== 'all' || !contactExport.value) {
    selectedPermissions.value = selectedPermissions.value.filter(
      p => p !== 'contact_manage'
    );
  }
};
const permissionsForSave = computed(() => {
  if (props.mode === 'edit' && !contactSettingsChanged.value)
    return selectedPermissions.value;
  return [
    ...selectedPermissions.value.filter(
      p =>
        !['contact_view_all', 'contact_view_inbox', 'contact_export'].includes(
          p
        )
    ),
    ...(contactVisibility.value !== 'none'
      ? [`contact_view_${contactVisibility.value}`]
      : []),
    ...(contactExport.value && contactVisibility.value !== 'none'
      ? ['contact_export']
      : []),
  ];
});

onMounted(() => {
  if (props.mode === 'edit') {
    populateEditForm();
  }
  // Focus the name input when mounted
  if (isBasicRole.value)
    contactSelect.value?.$el.querySelector('select').focus();
  else nameInput.value?.focus();
});

const getTranslationKey = base => {
  return props.mode === 'edit'
    ? `CUSTOM_ROLE.EDIT.${base}`
    : `CUSTOM_ROLE.ADD.${base}`;
};

const modalTitle = computed(() =>
  t(
    isBasicRole.value
      ? 'CUSTOM_ROLE.BASIC.EDIT_TITLE'
      : getTranslationKey('TITLE')
  )
);
const modalDescription = computed(() =>
  isBasicRole.value ? '' : t(getTranslationKey('DESC'))
);
const submitButtonText = computed(() =>
  t(
    isBasicRole.value
      ? 'CUSTOM_ROLE.CONTACT_ACCESS.SAVE'
      : getTranslationKey('SUBMIT')
  )
);

const handleCustomRole = async () => {
  v$.value.$touch();
  if (!isBasicRole.value && v$.value.$invalid) return;

  addCustomRole.showLoading = true;
  try {
    const roleData = {
      name: name.value,
      description: description.value,
      permissions: permissionsForSave.value,
    };

    if (isBasicRole.value) {
      await updateAccount({
        agent_contact_visibility: contactVisibility.value,
        agent_contact_export: contactExport.value,
      });
      useAlert(t('CUSTOM_ROLE.EDIT.API.SUCCESS_MESSAGE'));
    } else if (props.mode === 'edit') {
      await store.dispatch('customRole/updateCustomRole', {
        id: props.selectedRole.id,
        ...roleData,
      });
      useAlert(t('CUSTOM_ROLE.EDIT.API.SUCCESS_MESSAGE'));
    } else {
      await store.dispatch('customRole/createCustomRole', roleData);
      useAlert(t('CUSTOM_ROLE.ADD.API.SUCCESS_MESSAGE'));
    }

    resetForm();
    emit('close');
  } catch (error) {
    const errorMessage =
      error?.message || t(`CUSTOM_ROLE.FORM.API.ERROR_MESSAGE`);
    useAlert(errorMessage);
  } finally {
    addCustomRole.showLoading = false;
  }
};

const isSubmitDisabled = computed(
  () => (!isBasicRole.value && v$.value.$invalid) || addCustomRole.showLoading
);
</script>

<template>
  <div v-overlay-scrollbar class="flex flex-col h-auto overflow-auto">
    <woot-modal-header
      class="!px-3.5 !pt-3.5 !pb-0"
      :header-title="modalTitle"
      :header-content="modalDescription"
    />
    <form
      class="flex flex-col w-full !p-3.5"
      @submit.prevent="handleCustomRole"
    >
      <div v-if="!isBasicRole" class="w-full">
        <label :class="{ error: v$.name.$error }">
          {{ $t('CUSTOM_ROLE.FORM.NAME.LABEL') }}
          <input
            ref="nameInput"
            v-model.trim="name"
            type="text"
            :placeholder="$t('CUSTOM_ROLE.FORM.NAME.PLACEHOLDER')"
            @blur="v$.name.$touch"
          />
        </label>
      </div>

      <div v-if="!isBasicRole" class="w-full">
        <label :class="{ error: v$.description.$error }">
          {{ $t('CUSTOM_ROLE.FORM.DESCRIPTION.LABEL') }}

          <textarea
            v-model="description"
            :rows="3"
            :placeholder="$t('CUSTOM_ROLE.FORM.DESCRIPTION.PLACEHOLDER')"
            @blur="v$.description.$touch"
          />
        </label>
      </div>

      <div v-if="!isBasicRole" class="w-full">
        <label :class="{ 'text-n-ruby-9': v$.selectedPermissions.$error }">
          {{ $t('CUSTOM_ROLE.FORM.PERMISSIONS.LABEL') }}
        </label>
        <div class="flex flex-col gap-2.5 mb-4 mt-2">
          <div
            v-for="permission in displayedPermissions"
            :key="permission"
            class="flex items-center"
          >
            <input
              :id="permission"
              v-model="selectedPermissions"
              type="checkbox"
              :value="permission"
              name="permissions"
              class="ltr:mr-2 rtl:ml-2"
            />
            <label :for="permission" class="text-sm font-normal">
              {{ $t(`CUSTOM_ROLE.PERMISSIONS.${permission.toUpperCase()}`) }}
            </label>
          </div>
        </div>
      </div>

      <div class="flex flex-col gap-3">
        <label class="flex flex-col gap-1.5 text-sm text-n-slate-12">
          <span>{{ $t('CUSTOM_ROLE.CONTACT_ACCESS.LABEL') }}</span>
          <Select
            ref="contactSelect"
            v-model="contactVisibility"
            :options="visibilityOptions"
            :aria-label="$t('CUSTOM_ROLE.CONTACT_ACCESS.LABEL')"
            @update:model-value="restrictLegacyPermission"
          />
          <p
            v-if="contactVisibility === 'inbox'"
            class="mb-0 text-sm text-n-slate-11"
          >
            {{ $t('CUSTOM_ROLE.CONTACT_ACCESS.INBOX_HELP') }}
          </p>
        </label>
        <div class="flex items-center justify-between gap-3">
          <div class="flex flex-col gap-1.5">
            <label for="role-contact-export" class="text-sm text-n-slate-12">{{
              $t('CUSTOM_ROLE.CONTACT_ACCESS.EXPORT')
            }}</label>
            <p
              id="role-contact-export-help"
              class="mb-0 text-sm text-n-slate-11"
            >
              {{
                $t(
                  exportInPlan
                    ? 'CUSTOM_ROLE.CONTACT_ACCESS.EXPORT_HELP'
                    : 'CUSTOM_ROLE.CONTACT_ACCESS.EXPORT_PLAN'
                )
              }}
            </p>
          </div>
          <Switch
            id="role-contact-export"
            :model-value="
              exportInPlan && contactVisibility !== 'none' && contactExport
            "
            :disabled="!exportInPlan || contactVisibility === 'none'"
            :aria-label="$t('CUSTOM_ROLE.CONTACT_ACCESS.EXPORT')"
            aria-describedby="role-contact-export-help"
            @update:model-value="
              contactExport = $event;
              restrictLegacyPermission();
            "
          />
        </div>
      </div>
      <p v-if="legacyRestricted" class="mb-0 mt-3 text-sm text-n-slate-11">
        {{ $t('CUSTOM_ROLE.CONTACT_ACCESS.LEGACY_WARNING') }}
      </p>
      <div class="flex flex-row justify-end w-full gap-2 px-0 pt-3.5 pb-0">
        <Button
          intent="secondary"
          type="reset"
          :label="$t('CUSTOM_ROLE.FORM.CANCEL_BUTTON_TEXT')"
          @click.prevent="emit('close')"
        />
        <Button
          intent="primary"
          type="submit"
          :label="submitButtonText"
          :disabled="isSubmitDisabled"
          :is-loading="addCustomRole.showLoading"
        />
      </div>
    </form>
  </div>
</template>
