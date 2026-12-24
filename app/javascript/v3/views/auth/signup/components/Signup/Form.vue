<script setup>
import { ref, computed, reactive } from 'vue';
import DOMPurify from 'dompurify';
import { useVuelidate } from '@vuelidate/core';
import { required, minLength, maxLength, email } from '@vuelidate/validators';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import VueHcaptcha from '@hcaptcha/vue3-hcaptcha';
import Button from 'dashboard/components-next/button/Button.vue';
import AuthField from '../../../../../components/Auth/AuthField.vue';
import AuthFeedback from '../../../../../components/Auth/AuthFeedback.vue';
import PasswordRequirements from './PasswordRequirements.vue';
import { isValidPassword } from 'shared/helpers/Validators';
import GoogleOAuthButton from '../../../../../components/GoogleOauth/Button.vue';
import SimpleDivider from '../../../../../components/Divider/SimpleDivider.vue';
import { register } from '../../../../../api/auth';
import { isRateLimited } from '../../../../../helpers/AuthHelper';

const MIN_PASSWORD_LENGTH = 6;
const MAX_PASSWORD_LENGTH = 128;

const store = useStore();
const { t, locale } = useI18n();
const router = useRouter();

const hCaptcha = ref(null);
const isSignupInProgress = ref(false);
const registrationError = ref('');

const credentials = reactive({
  email: '',
  password: '',
  hCaptchaClientResponse: '',
});

const rules = {
  credentials: {
    email: {
      required,
      email,
    },
    password: {
      required,
      isValidPassword,
      minLength: minLength(MIN_PASSWORD_LENGTH),
      maxLength: maxLength(MAX_PASSWORD_LENGTH),
    },
  },
};

const v$ = useVuelidate(rules, { credentials });

const globalConfig = computed(() => store.getters['globalConfig/get']);

const termsLink = computed(() =>
  t('REGISTER.TERMS_ACCEPT')
    .replace('https://www.chatwoot.com/terms', globalConfig.value.termsURL)
    .replace(
      'https://www.chatwoot.com/privacy-policy',
      globalConfig.value.privacyURL
    )
);

const sanitizedTermsLink = computed(() => DOMPurify.sanitize(termsLink.value));

const allowedLoginMethods = computed(
  () => window.chatwootConfig.allowedLoginMethods || ['email']
);

const showGoogleOAuth = computed(
  () =>
    allowedLoginMethods.value.includes('google_oauth') &&
    Boolean(window.chatwootConfig.googleOAuthClientId)
);

const passwordError = computed(() => {
  if (!v$.value.credentials.password.$error) return '';
  return credentials.password.length < MIN_PASSWORD_LENGTH
    ? t('REGISTER.PASSWORD.ERROR')
    : t('REGISTER.PASSWORD.IS_INVALID_PASSWORD');
});

const performRegistration = async () => {
  isSignupInProgress.value = true;
  registrationError.value = '';
  try {
    await register({ ...credentials, locale: locale.value });
    router.push({
      name: 'auth_verify_email',
      state: { email: credentials.email },
    });
  } catch (error) {
    let errorMessage = error?.message || t('REGISTER.API.ERROR_MESSAGE');
    if (error?.message === 'Invalid Captcha') {
      errorMessage = t('REGISTER.CAPTCHA.ERROR');
    } else if (isRateLimited(error)) {
      errorMessage = t('LOGIN.API.TOO_MANY_REQUESTS');
    }
    if (globalConfig.value.hCaptchaSiteKey) {
      hCaptcha.value.reset();
      credentials.hCaptchaClientResponse = '';
    }
    registrationError.value = errorMessage;
  } finally {
    isSignupInProgress.value = false;
  }
};

const submit = () => {
  if (isSignupInProgress.value) return;
  v$.value.$touch();
  if (v$.value.$invalid) return;
  isSignupInProgress.value = true;
  if (globalConfig.value.hCaptchaSiteKey) {
    hCaptcha.value.execute();
  } else {
    performRegistration();
  }
};

const onRecaptchaVerified = token => {
  credentials.hCaptchaClientResponse = token;
  performRegistration();
};

const onCaptchaError = () => {
  isSignupInProgress.value = false;
  credentials.hCaptchaClientResponse = '';
  hCaptcha.value.reset();
  registrationError.value = t('REGISTER.CAPTCHA.ERROR');
};
</script>

<template>
  <div>
    <form class="space-y-3.5" novalidate @submit.prevent="submit">
      <AuthField
        id="email_address"
        v-model="credentials.email"
        compact
        type="email"
        name="email_address"
        autocomplete="email"
        required
        :label="$t('REGISTER.EMAIL.LABEL')"
        :placeholder="$t('LOGIN.EMAIL.PLACEHOLDER')"
        :error="v$.credentials.email.$error ? $t('REGISTER.EMAIL.ERROR') : ''"
        @blur="credentials.email && v$.credentials.email.$touch()"
      />
      <div>
        <AuthField
          id="password"
          v-model="credentials.password"
          compact
          type="password"
          name="password"
          autocomplete="new-password"
          :maxlength="MAX_PASSWORD_LENGTH"
          required
          describedby="signup-password-requirements"
          :label="$t('REGISTER.PASSWORD.LABEL')"
          :error="passwordError"
          @blur="credentials.password && v$.credentials.password.$touch()"
        />
        <PasswordRequirements
          id="signup-password-requirements"
          :password="credentials.password"
        />
      </div>
      <VueHcaptcha
        v-if="globalConfig.hCaptchaSiteKey"
        ref="hCaptcha"
        size="invisible"
        :sitekey="globalConfig.hCaptchaSiteKey"
        @verify="onRecaptchaVerified"
        @error="onCaptchaError"
        @expired="onCaptchaError"
        @challenge-expired="onCaptchaError"
        @closed="onCaptchaError"
      />
      <AuthFeedback v-if="registrationError" error>
        {{ registrationError }}
      </AuthFeedback>
      <Button
        type="submit"
        size="sm"
        intent="primary"
        class="w-full"
        data-testid="submit_button"
        :label="$t('REGISTER.SUBMIT')"
        :aria-busy="isSignupInProgress"
        :is-loading="isSignupInProgress"
        :disabled="isSignupInProgress"
      />
    </form>
    <div v-if="showGoogleOAuth" class="mt-5 space-y-2.5">
      <SimpleDivider
        :label="$t('REGISTER.OR')"
        bg="bg-n-solid-1 dark:bg-n-background"
        class="!my-0"
      />
      <GoogleOAuthButton>
        {{ $t('REGISTER.OAUTH.GOOGLE_SIGNUP') }}
      </GoogleOAuthButton>
      <p
        class="m-0 text-xs leading-[1.125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ $t('REGISTER.OAUTH.PASSWORD_NOTICE') }}
      </p>
    </div>
    <p
      class="ui-links mb-0 mt-5 text-xs leading-[1.125rem] !text-crm-menu-text dark:!text-crm-menu-text-dark"
      v-html="sanitizedTermsLink"
    />
  </div>
</template>
