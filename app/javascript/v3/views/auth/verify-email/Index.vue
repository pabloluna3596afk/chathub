<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useStore } from 'vuex';
import Button from 'dashboard/components-next/button/Button.vue';
import VueHcaptcha from '@hcaptcha/vue3-hcaptcha';
import AuthSplitLayout from '../../../components/Auth/AuthSplitLayout.vue';
import AuthHeading from '../../../components/Auth/AuthHeading.vue';
import AuthFeedback from '../../../components/Auth/AuthFeedback.vue';
import { resendConfirmation } from '../../../api/auth';

const props = defineProps({
  email: {
    type: String,
    default: '',
  },
});

const { t } = useI18n();
const router = useRouter();
const store = useStore();

if (!props.email) {
  router.push({ name: 'login' });
}

const globalConfig = computed(() => store.getters['globalConfig/get']);
const isResendingEmail = ref(false);
const resendStatus = ref('');
const resendFailed = ref(false);
const hCaptcha = ref(null);
let captchaToken = '';

const performResend = async () => {
  isResendingEmail.value = true;
  try {
    await resendConfirmation({
      email: props.email,
      hCaptchaClientResponse: captchaToken,
    });
    resendStatus.value = t('REGISTER.VERIFY_EMAIL.RESEND_SUCCESS');
  } catch {
    resendFailed.value = true;
    resendStatus.value = t('REGISTER.VERIFY_EMAIL.RESEND_ERROR');
  } finally {
    isResendingEmail.value = false;
    captchaToken = '';
    if (globalConfig.value.hCaptchaSiteKey) {
      hCaptcha.value.reset();
    }
  }
};

const handleResendEmail = () => {
  if (isResendingEmail.value) return;
  isResendingEmail.value = true;
  resendStatus.value = '';
  resendFailed.value = false;
  if (globalConfig.value.hCaptchaSiteKey) {
    hCaptcha.value.execute();
  } else {
    performResend();
  }
};

const onCaptchaVerified = token => {
  captchaToken = token;
  performResend();
};

const onCaptchaError = () => {
  isResendingEmail.value = false;
  captchaToken = '';
  hCaptcha.value.reset();
  resendFailed.value = true;
  resendStatus.value = t('REGISTER.CAPTCHA.ERROR');
};
</script>

<template>
  <AuthSplitLayout
    :title="$t('REGISTER.MARKETING.TITLE')"
    :subtitle="$t('REGISTER.MARKETING.SUBTITLE')"
  >
    <span
      class="i-lucide-mail mb-3 block size-8 text-crm-menu-strong dark:text-crm-menu-strong-dark"
      aria-hidden="true"
    />
    <AuthHeading :title="$t('REGISTER.VERIFY_EMAIL.TITLE')">
      {{ $t('REGISTER.VERIFY_EMAIL.DESCRIPTION', { email }) }}
    </AuthHeading>
    <div class="space-y-3.5">
      <VueHcaptcha
        v-if="globalConfig.hCaptchaSiteKey"
        ref="hCaptcha"
        size="invisible"
        :sitekey="globalConfig.hCaptchaSiteKey"
        @verify="onCaptchaVerified"
        @error="onCaptchaError"
        @expired="onCaptchaError"
        @challenge-expired="onCaptchaError"
        @closed="onCaptchaError"
      />
      <AuthFeedback v-if="resendStatus" :error="resendFailed">
        {{ resendStatus }}
      </AuthFeedback>
      <Button
        size="sm"
        intent="primary"
        class="w-full"
        data-testid="resend_email_button"
        :label="$t('REGISTER.VERIFY_EMAIL.RESEND')"
        :aria-busy="isResendingEmail"
        :is-loading="isResendingEmail"
        :disabled="isResendingEmail"
        @click="handleResendEmail"
      />
      <p class="!mt-5 mb-0 text-ctl">
        <router-link to="/app/login" class="ui-link">
          {{ $t('REGISTER.SIGN_IN') }}
        </router-link>
      </p>
    </div>
  </AuthSplitLayout>
</template>
