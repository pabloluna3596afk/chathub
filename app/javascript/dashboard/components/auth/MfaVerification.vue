<script setup>
import axios from 'axios';
import { ref, computed, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { handleOtpPaste } from 'shared/helpers/clipboard';
import {
  parseAPIErrorResponse,
  setAuthCredentials,
} from 'dashboard/store/utils/api';
import { useAccount } from 'dashboard/composables/useAccount';

import AuthHeading from 'v3/components/Auth/AuthHeading.vue';
import AuthField from 'v3/components/Auth/AuthField.vue';
import AuthFeedback from 'v3/components/Auth/AuthFeedback.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const props = defineProps({
  email: { type: String, default: undefined },
  ssoAuthToken: { type: String, default: undefined },
  mfaToken: {
    type: String,
    required: true,
  },
  verificationChannel: {
    type: String,
    default: null,
  },
});

const emit = defineEmits(['verified', 'cancel', 'setupRequired']);

const { t } = useI18n();
const { isOnChatwootCloud } = useAccount();

const OTP = 'otp';
const BACKUP = 'backup';

// State
const verificationMethod = ref(OTP);
const otpDigits = ref(['', '', '', '', '', '']);
const backupCode = ref('');
const rememberDevice = ref(true);
const isVerifying = ref(false);
const errorMessage = ref('');
const helpModalRef = ref(null);
const otpInputRefs = ref([]);

// Computed
const otpCode = computed(() => otpDigits.value.join(''));
const canSubmit = computed(() =>
  verificationMethod.value === OTP
    ? otpCode.value.length === 6
    : backupCode.value.length === 8
);

const contactDescKey = computed(() =>
  isOnChatwootCloud.value ? 'CONTACT_DESC_CLOUD' : 'CONTACT_DESC_SELF_HOSTED'
);
const isEmailChannel = computed(() => props.verificationChannel === 'email');
const verificationTitle = computed(() => {
  if (isEmailChannel.value) return t('MFA_VERIFICATION.DEVICE_TITLE');
  return t('MFA_VERIFICATION.TITLE');
});
const verificationDescription = computed(() => {
  if (isEmailChannel.value) return t('MFA_VERIFICATION.DEVICE_DESCRIPTION');
  return t('MFA_VERIFICATION.DESCRIPTION');
});
const codeLabel = computed(() => {
  if (isEmailChannel.value) return t('MFA_VERIFICATION.ENTER_EMAIL_CODE');
  return t('MFA_VERIFICATION.ENTER_OTP_CODE');
});

const methodTabs = computed(() => [
  { key: OTP, label: t('MFA_VERIFICATION.AUTHENTICATOR_APP') },
  { key: BACKUP, label: t('MFA_VERIFICATION.BACKUP_CODE') },
]);

const focusInput = i => otpInputRefs.value[i]?.focus();

// Verification
const handleVerification = async () => {
  if (!canSubmit.value || isVerifying.value) return;

  isVerifying.value = true;
  errorMessage.value = '';

  try {
    const payload = {
      mfa_token: props.mfaToken,
    };
    if (props.ssoAuthToken) {
      payload.email = props.email;
      payload.sso_auth_token = props.ssoAuthToken;
    }

    if (verificationMethod.value === OTP) {
      payload.otp_code = otpCode.value;
    } else {
      payload.backup_code = backupCode.value;
    }

    if (isEmailChannel.value) payload.remember_device = rememberDevice.value;

    const response = await axios.post('/auth/sign_in', payload);
    if (response.status === 206 && response.data?.mfa_setup_required) {
      emit('setupRequired', response.data);
      return;
    }
    setAuthCredentials(response);
    emit('verified', response.data);
  } catch (error) {
    errorMessage.value =
      parseAPIErrorResponse(error) || t('MFA_VERIFICATION.VERIFICATION_FAILED');

    // Clear inputs on error
    if (verificationMethod.value === OTP) {
      otpDigits.value.fill('');
      await nextTick();
      focusInput(0);
    } else {
      backupCode.value = '';
    }
  } finally {
    isVerifying.value = false;
  }
};

// OTP Input Handling
const handleOtpInput = async i => {
  const v = otpDigits.value[i];

  // Only allow numbers
  if (!/^\d*$/.test(v)) {
    otpDigits.value[i] = '';
    return;
  }

  // Move to next input if value entered
  if (v && i < 5) {
    await nextTick();
    focusInput(i + 1);
  }

  // Auto-submit if all digits entered
  if (otpCode.value.length === 6) {
    handleVerification();
  }
};

const handleBackspace = (e, i) => {
  if (!otpDigits.value[i] && i > 0) {
    e.preventDefault();
    focusInput(i - 1);
    otpDigits.value[i - 1] = '';
  }
};

const handleOtpCodePaste = e => {
  e.preventDefault();
  const code = handleOtpPaste(e, 6);

  if (code) {
    otpDigits.value = code.split('');
    handleVerification();
  }
};

// Alternative Actions
const handleTryAnotherMethod = () => {
  // Toggle between methods
  verificationMethod.value = verificationMethod.value === OTP ? BACKUP : OTP;
  otpDigits.value.fill('');
  backupCode.value = '';
  errorMessage.value = '';
};
</script>

<template>
  <div class="w-full">
    <div>
      <AuthHeading tag="h2" :title="verificationTitle">
        {{ verificationDescription }}
      </AuthHeading>

      <TabBar
        v-if="!isEmailChannel"
        class="mb-4"
        :tabs="methodTabs"
        :initial-active-tab="verificationMethod === OTP ? 0 : 1"
        @tab-changed="verificationMethod = $event.key"
      />

      <!-- Verification Form -->
      <form class="space-y-3.5" @submit.prevent="handleVerification">
        <!-- OTP Code Input -->
        <div v-if="verificationMethod === OTP">
          <label
            class="mb-1.5 block text-ctl font-normal text-crm-menu-strong dark:text-crm-menu-strong-dark"
          >
            {{ codeLabel }}
          </label>
          <div class="flex justify-between gap-2">
            <input
              v-for="(_, i) in otpDigits"
              :key="i"
              ref="otpInputRefs"
              v-model="otpDigits[i]"
              type="text"
              maxlength="1"
              pattern="[0-9]"
              inputmode="numeric"
              class="reset-base !mb-0 h-ctl-lg min-w-0 flex-1 rounded-ctl border-0 bg-ctl-raised !p-0 text-center text-base font-medium text-n-ink shadow-ctl-raised outline outline-1 outline-offset-[-1px] outline-transparent focus:outline-n-brand"
              @input="handleOtpInput(i)"
              @keydown.left.prevent="focusInput(i - 1)"
              @keydown.right.prevent="focusInput(i + 1)"
              @keydown.backspace="handleBackspace($event, i)"
              @paste="handleOtpCodePaste"
            />
          </div>
        </div>

        <!-- Backup Code Input -->
        <div v-if="verificationMethod === BACKUP && !isEmailChannel">
          <AuthField
            id="backup_code"
            v-model="backupCode"
            compact
            name="backup_code"
            type="text"
            data-testid="backup_code_input"
            :tabindex="1"
            required
            :label="$t('MFA_VERIFICATION.ENTER_BACKUP_CODE')"
            :placeholder="
              $t('MFA_VERIFICATION.BACKUP_CODE_PLACEHOLDER') || '000000'
            "
            @keyup.enter="handleVerification"
          />
        </div>

        <label
          v-if="isEmailChannel"
          class="flex cursor-pointer items-center gap-2 text-ctl text-crm-menu-text dark:text-crm-menu-text-dark"
        >
          <Checkbox v-model="rememberDevice" name="remember_device" />
          {{ $t('MFA_VERIFICATION.REMEMBER_DEVICE') }}
        </label>

        <!-- Error Message -->
        <AuthFeedback v-if="errorMessage" error>
          {{ errorMessage }}
        </AuthFeedback>

        <!-- Submit Button -->
        <NextButton
          size="sm"
          intent="primary"
          type="submit"
          data-testid="submit_button"
          class="w-full"
          :tabindex="2"
          :label="$t('MFA_VERIFICATION.VERIFY_BUTTON')"
          :disabled="!canSubmit || isVerifying"
          :is-loading="isVerifying"
        />

        <!-- Alternative Actions -->
        <div
          v-if="!isEmailChannel"
          class="flex flex-wrap items-center gap-x-4 gap-y-2"
        >
          <NextButton
            sm
            link
            type="button"
            class="hover:!no-underline"
            :tabindex="2"
            :label="$t('MFA_VERIFICATION.TRY_ANOTHER_METHOD')"
            @click="handleTryAnotherMethod"
          />
          <NextButton
            sm
            slate
            link
            type="button"
            class="hover:!no-underline"
            :tabindex="3"
            :label="$t('MFA_VERIFICATION.CANCEL_LOGIN')"
            @click="() => emit('cancel')"
          />
        </div>
      </form>
    </div>

    <!-- Help Text -->
    <div
      v-if="!isEmailChannel"
      class="mt-5 flex flex-wrap items-center gap-x-1.5 gap-y-1"
    >
      <p class="m-0 text-ctl text-crm-menu-text dark:text-crm-menu-text-dark">
        {{ $t('MFA_VERIFICATION.HELP_TEXT') }}
      </p>
      <NextButton
        sm
        link
        type="button"
        class="hover:!no-underline"
        :tabindex="4"
        :label="$t('MFA_VERIFICATION.LEARN_MORE')"
        @click="helpModalRef?.open()"
      />
    </div>

    <!-- Help Modal -->
    <Dialog
      ref="helpModalRef"
      :title="$t('MFA_VERIFICATION.HELP_MODAL.TITLE')"
      :show-confirm-button="false"
      class="[&>dialog>div]:bg-n-alpha-3 [&>dialog>div]:rounded-lg"
      @confirm="helpModalRef?.close()"
    >
      <div class="space-y-4 text-sm text-n-slate-11">
        <div v-for="section in ['AUTHENTICATOR', 'BACKUP']" :key="section">
          <h4 class="font-medium text-n-slate-12 mb-2">
            {{ $t(`MFA_VERIFICATION.HELP_MODAL.${section}_TITLE`) }}
          </h4>
          <p>{{ $t(`MFA_VERIFICATION.HELP_MODAL.${section}_DESC`) }}</p>
        </div>
        <div>
          <h4 class="font-medium text-n-slate-12 mb-2">
            {{ $t('MFA_VERIFICATION.HELP_MODAL.CONTACT_TITLE') }}
          </h4>
          <p>{{ $t(`MFA_VERIFICATION.HELP_MODAL.${contactDescKey}`) }}</p>
        </div>
      </div>
    </Dialog>
  </div>
</template>
