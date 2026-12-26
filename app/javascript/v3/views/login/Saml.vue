<script setup>
import { ref, onMounted } from 'vue';
import { required, email } from '@vuelidate/validators';
import { useVuelidate } from '@vuelidate/core';
import { useI18n } from 'vue-i18n';

// components
import AuthSplitLayout from '../../components/Auth/AuthSplitLayout.vue';
import AuthHeading from '../../components/Auth/AuthHeading.vue';
import AuthField from '../../components/Auth/AuthField.vue';
import AuthFeedback from '../../components/Auth/AuthFeedback.vue';
import ShopifyPendingNotice from '../../components/Auth/ShopifyPendingNotice.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';

defineProps({
  authError: {
    type: String,
    default: '',
  },
  target: {
    type: String,
    default: 'web',
  },
});

const { t } = useI18n();

const credentials = ref({
  email: '',
});

const loginApi = ref({
  showLoading: false,
});

const validations = {
  credentials: {
    email: {
      required,
      email,
    },
  },
};

const v$ = useVuelidate(validations, { credentials });

// Native POST to the identity provider: only stop it when the email is wrong.
const handleSubmit = event => {
  v$.value.$touch();
  if (v$.value.$invalid) {
    event.preventDefault();
    return;
  }
  loginApi.value.showLoading = true;
};

const csrfToken = ref('');

onMounted(() => {
  csrfToken.value =
    document
      .querySelector('meta[name="csrf-token"]')
      ?.getAttribute('content') || '';
});
</script>

<template>
  <AuthSplitLayout
    :title="$t('LOGIN.MARKETING.TITLE')"
    :subtitle="$t('LOGIN.MARKETING.SUBTITLE')"
  >
    <AuthHeading :title="t('LOGIN.SAML.TITLE')">
      {{ t('LOGIN.SAML.SUBTITLE') }}
    </AuthHeading>
    <ShopifyPendingNotice />
    <form
      class="space-y-3.5"
      method="POST"
      action="/api/v1/auth/saml_login"
      novalidate
      @submit="handleSubmit"
    >
      <AuthField
        id="email"
        v-model="credentials.email"
        compact
        name="email"
        type="email"
        autocomplete="email"
        required
        :label="t('LOGIN.SAML.WORK_EMAIL.LABEL')"
        :placeholder="t('LOGIN.EMAIL.PLACEHOLDER')"
        :error="v$.credentials.email.$error ? t('LOGIN.EMAIL.ERROR') : ''"
        @blur="credentials.email && v$.credentials.email.$touch()"
      />
      <input type="hidden" name="authenticity_token" :value="csrfToken" />
      <input type="hidden" name="target" :value="target" />
      <AuthFeedback v-if="authError" error>
        {{ t('LOGIN.SAML.API.ERROR_MESSAGE') }}
      </AuthFeedback>
      <NextButton
        size="sm"
        intent="primary"
        type="submit"
        class="w-full"
        :label="t('LOGIN.SAML.SUBMIT')"
        :disabled="loginApi.showLoading"
        :is-loading="loginApi.showLoading"
      />
    </form>
    <p class="mb-0 mt-5 text-ctl">
      <router-link to="/app/login" class="ui-link">
        {{ t('LOGIN.SAML.BACK_TO_LOGIN') }}
      </router-link>
    </p>
  </AuthSplitLayout>
</template>
