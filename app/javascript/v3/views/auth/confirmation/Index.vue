<script setup>
import { computed, onMounted, ref } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { email as isEmail } from '@vuelidate/validators';
import VueHcaptcha from '@hcaptcha/vue3-hcaptcha';
import { DEFAULT_REDIRECT_URL } from 'dashboard/constants/globals';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import AuthSplitLayout from '../../../components/Auth/AuthSplitLayout.vue';
import AuthHeading from '../../../components/Auth/AuthHeading.vue';
import AuthField from '../../../components/Auth/AuthField.vue';
import AuthFeedback from '../../../components/Auth/AuthFeedback.vue';
import { resendConfirmation, verifyPasswordToken } from '../../../api/auth';

const props = defineProps({
  confirmationToken: {
    type: String,
    default: '',
  },
});

const { t } = useI18n();
const store = useStore();
const globalConfig = computed(() => store.getters['globalConfig/get']);
const hasConfirmationError = ref(false);
const email = ref('');
const isResendingEmail = ref(false);
const resendStatus = ref('');
const resendFailed = ref(false);
const emailTouched = ref(false);
const hCaptcha = ref(null);
const isEmailValid = computed(
  () => Boolean(email.value) && isEmail.$validator(email.value)
);

onMounted(async () => {
  try {
    const user = await verifyPasswordToken({
      confirmationToken: props.confirmationToken,
    });
    window.location = user?.redirectUrl || DEFAULT_REDIRECT_URL;
  } catch {
    hasConfirmationError.value = true;
  }
});

const performResend = async (token = '') => {
  try {
    await resendConfirmation({
      email: email.value,
      hCaptchaClientResponse: token,
    });
    resendStatus.value = 'REGISTER.VERIFY_EMAIL.RESEND_SUCCESS';
  } catch {
    resendFailed.value = true;
    resendStatus.value = 'REGISTER.VERIFY_EMAIL.RESEND_ERROR';
  } finally {
    isResendingEmail.value = false;
    if (globalConfig.value.hCaptchaSiteKey) {
      hCaptcha.value.reset();
    }
  }
};

const handleResendEmail = () => {
  emailTouched.value = true;
  if (isResendingEmail.value || !isEmailValid.value) return;
  isResendingEmail.value = true;
  resendStatus.value = '';
  resendFailed.value = false;
  if (globalConfig.value.hCaptchaSiteKey) {
    hCaptcha.value.execute();
  } else {
    performResend();
  }
};

const onCaptchaError = () => {
  isResendingEmail.value = false;
  resendFailed.value = true;
  resendStatus.value = 'REGISTER.CAPTCHA.ERROR';
  hCaptcha.value.reset();
};
</script>

<template>
  <AuthSplitLayout
    :title="t('REGISTER.MARKETING.TITLE')"
    :subtitle="t('REGISTER.MARKETING.SUBTITLE')"
  >
    <section v-if="hasConfirmationError">
      <div role="alert">
        <AuthHeading :title="t('REGISTER.CONFIRMATION.ERROR_TITLE')">
          {{ t('REGISTER.CONFIRMATION.ERROR_DESCRIPTION') }}
        </AuthHeading>
      </div>
      <form class="space-y-3.5" novalidate @submit.prevent="handleResendEmail">
        <AuthField
          id="email"
          v-model="email"
          compact
          type="email"
          name="email"
          autocomplete="email"
          required
          :disabled="isResendingEmail"
          :label="t('REGISTER.EMAIL.LABEL')"
          :placeholder="t('LOGIN.EMAIL.PLACEHOLDER')"
          :error="
            emailTouched && !isEmailValid ? t('REGISTER.EMAIL.ERROR') : ''
          "
        />
        <VueHcaptcha
          v-if="globalConfig.hCaptchaSiteKey"
          ref="hCaptcha"
          size="invisible"
          :sitekey="globalConfig.hCaptchaSiteKey"
          @verify="performResend"
          @error="onCaptchaError"
          @expired="onCaptchaError"
          @challenge-expired="onCaptchaError"
          @closed="onCaptchaError"
        />
        <AuthFeedback
          v-if="resendStatus"
          data-testid="resend_status"
          :error="resendFailed"
        >
          {{ t(resendStatus) }}
        </AuthFeedback>
        <NextButton
          type="submit"
          size="sm"
          intent="primary"
          class="w-full"
          :label="t('REGISTER.CONFIRMATION.RESEND')"
          :disabled="isResendingEmail"
          :is-loading="isResendingEmail"
        />
      </form>
      <p class="mb-0 mt-5 text-ctl">
        <router-link :to="{ name: 'login' }" class="ui-link">
          {{ t('REGISTER.CONFIRMATION.LOGIN') }}
        </router-link>
      </p>
    </section>
    <p
      v-else
      role="status"
      class="m-0 flex items-center gap-2 text-ctl text-crm-menu-text dark:text-crm-menu-text-dark"
    >
      <Spinner :size="16" />{{ t('CONFIRM_EMAIL') }}
    </p>
  </AuthSplitLayout>
</template>
