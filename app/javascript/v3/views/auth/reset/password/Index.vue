<script>
import { useVuelidate } from '@vuelidate/core';
import { required, minLength, email } from '@vuelidate/validators';
import { useBranding } from 'shared/composables/useBranding';
import AuthSplitLayout from '../../../../components/Auth/AuthSplitLayout.vue';
import AuthHeading from '../../../../components/Auth/AuthHeading.vue';
import AuthField from '../../../../components/Auth/AuthField.vue';
import AuthFeedback from '../../../../components/Auth/AuthFeedback.vue';
import { isRateLimited } from '../../../../helpers/AuthHelper';
import { resetPassword } from '../../../../api/auth';
import NextButton from 'dashboard/components-next/button/Button.vue';

export default {
  components: {
    AuthSplitLayout,
    AuthHeading,
    AuthField,
    AuthFeedback,
    NextButton,
  },
  setup() {
    const { replaceInstallationName } = useBranding();
    return { v$: useVuelidate(), replaceInstallationName };
  },
  data() {
    return {
      credentials: { email: '' },
      resetPassword: {
        message: '',
        hasError: false,
        showLoading: false,
      },
    };
  },
  validations() {
    return {
      credentials: {
        email: {
          required,
          email,
          minLength: minLength(4),
        },
      },
    };
  },
  methods: {
    showMessage(message, hasError = false) {
      Object.assign(this.resetPassword, {
        showLoading: false,
        message,
        hasError,
      });
    },
    submit() {
      this.v$.$touch();
      if (this.v$.$invalid) return;
      this.resetPassword.message = '';
      this.resetPassword.showLoading = true;
      resetPassword(this.credentials)
        .then(res => {
          let successMessage = this.$t('RESET_PASSWORD.API.SUCCESS_MESSAGE');
          if (res.data && res.data.message) {
            successMessage = res.data.message;
          }
          this.showMessage(successMessage);
        })
        .catch(error => {
          let errorMessage = this.$t('RESET_PASSWORD.API.ERROR_MESSAGE');
          if (isRateLimited(error)) {
            errorMessage = this.$t('LOGIN.API.TOO_MANY_REQUESTS');
          } else if (error?.response?.data?.message) {
            errorMessage = error.response.data.message;
          }
          this.showMessage(errorMessage, true);
        });
    },
  },
};
</script>

<template>
  <AuthSplitLayout
    :title="$t('LOGIN.MARKETING.TITLE')"
    :subtitle="$t('LOGIN.MARKETING.SUBTITLE')"
  >
    <AuthHeading :title="$t('RESET_PASSWORD.TITLE')">
      {{ replaceInstallationName($t('RESET_PASSWORD.DESCRIPTION')) }}
    </AuthHeading>
    <form class="space-y-3.5" novalidate @submit.prevent="submit">
      <AuthField
        id="email_address"
        v-model="credentials.email"
        compact
        type="email"
        name="email_address"
        autocomplete="email"
        required
        :label="$t('RESET_PASSWORD.EMAIL.LABEL')"
        :placeholder="$t('LOGIN.EMAIL.PLACEHOLDER')"
        :error="
          v$.credentials.email.$error ? $t('RESET_PASSWORD.EMAIL.ERROR') : ''
        "
      />
      <AuthFeedback
        v-if="resetPassword.message"
        :error="resetPassword.hasError"
      >
        {{ resetPassword.message }}
      </AuthFeedback>
      <NextButton
        size="sm"
        intent="primary"
        type="submit"
        data-testid="submit_button"
        class="w-full"
        :label="$t('RESET_PASSWORD.SUBMIT')"
        :disabled="resetPassword.showLoading"
        :is-loading="resetPassword.showLoading"
      />
    </form>
    <p class="mb-0 mt-5 text-ctl">
      <router-link to="/app/login" class="ui-link">
        {{ $t('RESET_PASSWORD.BACK_TO_LOGIN') }}
      </router-link>
    </p>
  </AuthSplitLayout>
</template>
