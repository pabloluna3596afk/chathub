<script setup>
import { ref } from 'vue';
import axios from 'axios';
import { useI18n } from 'vue-i18n';
import {
  parseAPIErrorResponse,
  setAuthCredentials,
} from 'dashboard/store/utils/api';
import AuthHeading from 'v3/components/Auth/AuthHeading.vue';
import MfaSetupWizard from 'dashboard/routes/dashboard/settings/profile/MfaSetupWizard.vue';

const props = defineProps({
  email: { type: String, default: undefined },
  ssoAuthToken: { type: String, default: undefined },
  mfaSetupToken: { type: String, required: true },
  provisioningUrl: { type: String, required: true },
  secret: { type: String, required: true },
});
const emit = defineEmits(['verified', 'cancel']);
const { t } = useI18n();
const wizard = ref(null);
const backupCodes = ref([]);
const authResponse = ref(null);

const complete = () => {
  if (!authResponse.value) return;
  setAuthCredentials(authResponse.value);
  emit('verified', authResponse.value.data);
};

const verify = async otpCode => {
  try {
    authResponse.value = await axios.post('/auth/sign_in', {
      mfa_setup_token: props.mfaSetupToken,
      otp_code: otpCode,
      ...(props.ssoAuthToken
        ? { email: props.email, sso_auth_token: props.ssoAuthToken }
        : {}),
    });
    backupCodes.value = authResponse.value.data.backup_codes || [];
    if (!backupCodes.value.length) complete();
  } catch (error) {
    wizard.value?.handleVerificationError(
      parseAPIErrorResponse(error) || t('MFA_SETTINGS.SETUP.INVALID_CODE')
    );
  }
};
</script>

<template>
  <div>
    <AuthHeading tag="h2" :title="$t('MFA_ENFORCED_SETUP.TITLE')">
      {{ $t('MFA_ENFORCED_SETUP.DESCRIPTION') }}
    </AuthHeading>
    <MfaSetupWizard
      ref="wizard"
      show-setup
      :mfa-enabled="false"
      :provisioning-uri="provisioningUrl"
      :secret-key="secret"
      :backup-codes="backupCodes"
      @verify="verify"
      @complete="complete"
      @cancel="emit('cancel')"
    />
  </div>
</template>
