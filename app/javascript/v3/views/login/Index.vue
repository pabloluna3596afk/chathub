<script setup>
import { computed, onMounted, reactive, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { required, email as emailValidator } from '@vuelidate/validators';
import { useVuelidate } from '@vuelidate/core';
import { login } from '../../api/auth';
import wootAPI from '../../api/apiClient';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { SESSION_STORAGE_KEYS } from 'dashboard/constants/sessionStorage';
import SessionStorage from 'shared/helpers/sessionStorage';
import { useBranding } from 'shared/composables/useBranding';
import AnalyticsHelper from 'dashboard/helper/AnalyticsHelper';
import { SESSION_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';
import SimpleDivider from '../../components/Divider/SimpleDivider.vue';
import GoogleOAuthButton from '../../components/GoogleOauth/Button.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import MfaVerification from 'dashboard/components/auth/MfaVerification.vue';
import MfaEnforcedSetup from 'dashboard/components/auth/MfaEnforcedSetup.vue';
import SessionLimitOverlay from 'dashboard/components/auth/SessionLimitOverlay.vue';
import AuthSplitLayout from '../../components/Auth/AuthSplitLayout.vue';
import AuthHeading from '../../components/Auth/AuthHeading.vue';
import AuthField from '../../components/Auth/AuthField.vue';
import AuthFeedback from '../../components/Auth/AuthFeedback.vue';
import ShopifyPendingNotice from '../../components/Auth/ShopifyPendingNotice.vue';
import { getReturnURLOrDefault, isRateLimited } from '../../helpers/AuthHelper';

const props = defineProps({
  ssoAuthToken: { type: String, default: '' },
  ssoAccountId: { type: String, default: '' },
  ssoConversationId: { type: String, default: '' },
  redirectUrl: { type: String, default: '' },
  email: { type: String, default: '' },
  authError: { type: String, default: '' },
});

const IMPERSONATION_URL_SEARCH_KEY = 'impersonation';
const USER_NOT_CONFIRMED_ERROR_CODE = 'user_not_confirmed';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const { replaceInstallationName } = useBranding();
const globalConfig = useMapGetter('globalConfig/get');
const credentials = reactive({ email: '', password: '' });
const loginApi = reactive({
  error: '',
  showLoading: false,
  hasErrored: false,
});
const mfaRequired = ref(false);
const mfaToken = ref(null);
const verificationChannel = ref(null);
const mfaSetup = ref(null);
const sessionsLimitReached = ref(false);
const limitedSessions = ref([]);
const v$ = useVuelidate(
  {
    credentials: {
      password: { required },
      email: { required, email: emailValidator },
    },
  },
  { credentials }
);

const allowedLoginMethods = computed(
  () => window.chatwootConfig.allowedLoginMethods || ['email']
);
const showGoogleOAuth = computed(
  () =>
    allowedLoginMethods.value.includes('google_oauth') &&
    Boolean(window.chatwootConfig.googleOAuthClientId)
);
const showSignupLink = computed(
  () => window.chatwootConfig.signupEnabled === 'true'
);
const showSamlLogin = computed(() =>
  allowedLoginMethods.value.includes('saml')
);
const isCredentialsStep = computed(
  () => !mfaSetup.value && !sessionsLimitReached.value && !mfaRequired.value
);
const isStaging = computed(
  () => globalConfig.value.deploymentEnv === 'staging'
);

function getAuthErrorMessage() {
  switch (props.authError) {
    case 'access-denied':
      return t('LOGIN.OAUTH.SIGN_IN_FAILED');
    case 'no-account-found':
      return t('LOGIN.OAUTH.NO_ACCOUNT_FOUND');
    case 'business-account-only':
      return t('LOGIN.OAUTH.BUSINESS_ACCOUNTS_ONLY');
    case 'saml-authentication-failed':
    case 'saml-not-enabled':
      return t('LOGIN.SAML.API.ERROR_MESSAGE');
    default:
      return t('LOGIN.API.UNAUTH');
  }
}

onMounted(() => {
  if (!props.authError) return;

  loginApi.error = getAuthErrorMessage();
  const clearAuthError = () => {
    router.replace({ query: { ...route.query, error: undefined } });
  };
  if (window.requestIdleCallback) {
    window.requestIdleCallback(clearAuthError);
  } else {
    setTimeout(clearAuthError, 0);
  }
});

function showSuccessMessage() {
  loginApi.showLoading = false;
  useAlert(t('LOGIN.API.SUCCESS_MESSAGE'));
}

function showLoginError(error) {
  loginApi.showLoading = false;
  loginApi.hasErrored = true;
  loginApi.error = isRateLimited(error)
    ? t('LOGIN.API.TOO_MANY_REQUESTS')
    : error?.message || t('LOGIN.API.UNAUTH');
}

function handleImpersonation() {
  const urlParams = new URLSearchParams(window.location.search);
  if (urlParams.get(IMPERSONATION_URL_SEARCH_KEY)) {
    SessionStorage.set(SESSION_STORAGE_KEYS.IMPERSONATION_USER, true);
  }
}

function getLoginCredentials() {
  return {
    email: props.email ? decodeURIComponent(props.email) : credentials.email,
    password: credentials.password,
    sso_auth_token: props.ssoAuthToken,
    ssoAccountId: props.ssoAccountId,
    ssoConversationId: props.ssoConversationId,
    redirectUrl: props.redirectUrl,
  };
}

function submitLogin() {
  loginApi.hasErrored = false;
  loginApi.error = '';
  loginApi.showLoading = true;
  const loginCredentials = getLoginCredentials();

  login(loginCredentials)
    .then(result => {
      if (result?.mfaRequired) {
        loginApi.showLoading = false;
        mfaRequired.value = true;
        mfaToken.value = result.mfaToken;
        verificationChannel.value = result.verificationChannel;
        return;
      }
      if (result?.mfaSetupRequired) {
        loginApi.showLoading = false;
        mfaSetup.value = result;
        return;
      }
      if (result?.sessionsLimitReached) {
        loginApi.showLoading = false;
        sessionsLimitReached.value = true;
        limitedSessions.value = result.sessions;
        AnalyticsHelper.track(SESSION_EVENTS.LIMIT_HIT);
        return;
      }
      handleImpersonation();
      showSuccessMessage();
    })
    .catch(response => {
      if (response?.errorCode === USER_NOT_CONFIRMED_ERROR_CODE) {
        loginApi.showLoading = false;
        router.push({
          name: 'auth_verify_email',
          state: { email: loginCredentials.email },
        });
        return;
      }
      if (props.email) {
        window.location = '/app/login';
      }
      showLoginError(response);
    });
}

function submitFormLogin() {
  v$.value.$touch();
  if (v$.value.$invalid) return;
  submitLogin();
}

async function getMfaRedirectURL() {
  let user = null;
  try {
    const response = await wootAPI.get('auth/validate_token');
    user = response.data.payload.data;
  } catch (e) {
    user = null;
  }
  return getReturnURLOrDefault(user);
}

async function handleMfaVerified() {
  handleImpersonation();
  window.location = await getMfaRedirectURL();
}

function handleMfaCancel() {
  mfaSetup.value = null;
  mfaRequired.value = false;
  mfaToken.value = null;
  verificationChannel.value = null;
  credentials.password = '';
}

function handleMfaSetupRequired(data) {
  mfaRequired.value = false;
  mfaToken.value = null;
  verificationChannel.value = null;
  mfaSetup.value = data;
}

async function handleMfaSetupVerified() {
  window.location = await getMfaRedirectURL();
}

function retryLoginWithParams(extraParams) {
  sessionsLimitReached.value = false;
  limitedSessions.value = [];
  loginApi.showLoading = true;
  login({ ...getLoginCredentials(), ...extraParams })
    .then(result => {
      if (result?.sessionsLimitReached) {
        loginApi.showLoading = false;
        sessionsLimitReached.value = true;
        limitedSessions.value = result.sessions;
        AnalyticsHelper.track(SESSION_EVENTS.LIMIT_HIT);
        return;
      }
      handleImpersonation();
      showSuccessMessage();
    })
    .catch(response => {
      showLoginError(response);
    });
}

function handleSessionRevoke(sessionId) {
  retryLoginWithParams({ revoke_session_id: sessionId });
}

function handleSessionRevokeAll() {
  retryLoginWithParams({ revoke_all_sessions: true });
}

function handleSessionLimitCancel() {
  sessionsLimitReached.value = false;
  limitedSessions.value = [];
  credentials.password = '';
}

if (props.ssoAuthToken) {
  submitLogin();
}
</script>

<template>
  <AuthSplitLayout
    :title="$t('LOGIN.MARKETING.TITLE')"
    :subtitle="$t('LOGIN.MARKETING.SUBTITLE')"
  >
    <AuthHeading
      v-if="isCredentialsStep"
      :title="replaceInstallationName($t('LOGIN.TITLE'))"
    >
      <template v-if="showSignupLink" #default>
        {{ $t('LOGIN.SIGNUP_PROMPT') }}
        <router-link to="/app/auth/signup" class="ui-link">
          {{ $t('LOGIN.CREATE_NEW_ACCOUNT') }}
        </router-link>
      </template>
    </AuthHeading>
    <ShopifyPendingNotice v-if="isCredentialsStep" />
    <p
      v-if="isStaging && isCredentialsStep"
      class="mb-5 mt-0 text-xs font-medium text-n-amber-11"
    >
      {{ $t('LOGIN.STAGING_LABEL') }}
    </p>

    <section v-if="mfaSetup">
      <MfaEnforcedSetup
        :email="getLoginCredentials().email"
        :sso-auth-token="ssoAuthToken"
        :mfa-setup-token="mfaSetup.mfa_setup_token"
        :provisioning-url="mfaSetup.provisioning_url"
        :secret="mfaSetup.secret"
        @verified="handleMfaSetupVerified"
        @cancel="handleMfaCancel"
      />
    </section>

    <section v-else-if="sessionsLimitReached">
      <SessionLimitOverlay
        :sessions="limitedSessions"
        @revoke="handleSessionRevoke"
        @revoke-all="handleSessionRevokeAll"
        @cancel="handleSessionLimitCancel"
      />
    </section>

    <section v-else-if="mfaRequired">
      <MfaVerification
        :email="getLoginCredentials().email"
        :sso-auth-token="ssoAuthToken"
        :mfa-token="mfaToken"
        :verification-channel="verificationChannel"
        @verified="handleMfaVerified"
        @setup-required="handleMfaSetupRequired"
        @cancel="handleMfaCancel"
      />
    </section>

    <section v-else :class="{ 'animate-wiggle': loginApi.hasErrored }">
      <div v-if="!email">
        <form class="space-y-3.5" novalidate @submit.prevent="submitFormLogin">
          <AuthField
            id="email_address"
            v-model="credentials.email"
            compact
            name="email_address"
            type="email"
            autocomplete="username"
            data-testid="email_input"
            required
            :label="$t('LOGIN.EMAIL.LABEL')"
            :placeholder="$t('LOGIN.EMAIL.PLACEHOLDER')"
            :error="v$.credentials.email.$error ? $t('LOGIN.EMAIL.ERROR') : ''"
          />
          <AuthField
            id="password"
            v-model="credentials.password"
            compact
            type="password"
            name="password"
            autocomplete="current-password"
            data-testid="password_input"
            required
            :label="$t('LOGIN.PASSWORD.LABEL')"
            :error="
              v$.credentials.password.$error ? $t('LOGIN.PASSWORD.ERROR') : ''
            "
          >
            <template v-if="!globalConfig.disableUserProfileUpdate" #aside>
              <router-link to="/app/auth/reset/password" class="ui-link">
                {{ $t('LOGIN.FORGOT_PASSWORD') }}
              </router-link>
            </template>
          </AuthField>
          <AuthFeedback v-if="loginApi.error" error>
            {{ loginApi.error }}
          </AuthFeedback>
          <Button
            type="submit"
            size="sm"
            intent="primary"
            class="w-full"
            data-testid="submit_button"
            :label="$t('LOGIN.SUBMIT')"
            :aria-busy="loginApi.showLoading"
            :is-loading="loginApi.showLoading"
            :disabled="loginApi.showLoading"
          />
        </form>

        <div v-if="showGoogleOAuth || showSamlLogin" class="mt-5 space-y-2.5">
          <SimpleDivider
            class="!my-0"
            :label="$t('LOGIN.OR')"
            bg="bg-n-solid-1 dark:bg-n-background"
          />
          <GoogleOAuthButton
            v-if="showGoogleOAuth"
            :sso-account-id="ssoAccountId"
            :sso-conversation-id="ssoConversationId"
            :redirect-url="redirectUrl"
          />
          <router-link
            v-if="showSamlLogin"
            v-slot="{ navigate }"
            to="/app/login/sso"
            custom
          >
            <Button
              size="sm"
              intent="secondary"
              class="w-full"
              data-testid="sso_button"
              :label="$t('LOGIN.SAML.LABEL')"
              @click="navigate"
            />
          </router-link>
        </div>
      </div>
      <div v-else class="flex items-center justify-center text-n-brand">
        <Spinner />
      </div>
    </section>
  </AuthSplitLayout>
</template>
