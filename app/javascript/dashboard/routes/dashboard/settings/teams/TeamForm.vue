<script>
import validations from './helpers/validations';
import FormInput from 'dashboard/components-next/input/Input.vue';
import { reactive, defineAsyncComponent, getCurrentInstance } from 'vue';
import { useFormSave } from 'dashboard/composables/useFormSave';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { useVuelidate } from '@vuelidate/core';
import { useI18n } from 'vue-i18n';

import NextButton from 'dashboard/components-next/button/Button.vue';
import Popover from 'dashboard/components-next/popover/Popover.vue';
import EmojiIcon from 'dashboard/components-next/emoji-icon-picker/EmojiIcon.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

const EmojiIconPicker = defineAsyncComponent(
  () =>
    import('dashboard/components-next/emoji-icon-picker/EmojiIconPicker.vue')
);

export default {
  components: {
    SaveBar,
    NextButton,
    Popover,
    FormInput,
    EmojiIcon,
    Icon,
    EmojiIconPicker,
  },
  props: {
    editing: { type: Boolean, default: false },
    afterSave: { type: Function, default: () => {} },
    onSubmit: {
      type: Function,
      default: () => {},
    },
    submitInProgress: {
      type: Boolean,
      default: false,
    },
    formData: {
      type: Object,
      default: () => {},
    },
    submitButtonText: {
      type: String,
      default: '',
    },
  },
  setup(props) {
    const formData = props.formData || {};
    const {
      description = '',
      name: title = '',
      allow_auto_assign: allowAutoAssign = true,
      icon = '',
      icon_color: iconColor = '',
    } = formData;

    const state = reactive({
      description,
      title,
      allowAutoAssign,
      icon,
      iconColor,
    });

    const { t } = useI18n();
    const rules = validations(t);
    const v$ = useVuelidate(rules, state);
    const vm = getCurrentInstance().proxy;
    const formSave = useFormSave({
      read: () => state,
      restore: saved => Object.assign(state, saved),
      persist: () => vm.handleSubmit(),
      label: () => t('TEAMS_SETTINGS.EDIT_FLOW.CREATE.TITLE'),
      errorMessage: () => t('TEAMS_SETTINGS.TEAM_FORM.ERROR_MESSAGE'),
      afterSave: () => props.afterSave(),
    });
    return { state, v$, formSave };
  },
  methods: {
    onSelectIcon({ type, value, color }) {
      this.state.icon = value;
      this.state.iconColor = type === 'icon' ? color : '';
    },
    onColorChange(color) {
      this.state.iconColor = color;
    },
    onRemoveIcon() {
      this.state.icon = '';
      this.state.iconColor = '';
    },
    handleSubmit() {
      this.v$.$touch();
      if (this.v$.$invalid) {
        return false;
      }
      return this.onSubmit({
        description: this.state.description,
        name: this.state.title,
        allow_auto_assign: this.state.allowAutoAssign,
        icon: this.state.icon,
        icon_color: this.state.iconColor,
      });
    },
  },
};
</script>

<template>
  <div class="flex-shrink-0 w-full">
    <form
      class="mx-0 grid gap-4"
      @submit.prevent="editing ? formSave.save() : handleSubmit()"
    >
      <div class="relative">
        <FormInput
          v-model="state.title"
          class="sm:pb-4 sm:[&>label]:leading-6 sm:[&>label]:mb-0"
          custom-input-class="!ps-12 !rounded-md"
          name="title"
          :label="$t('TEAMS_SETTINGS.FORM.NAME.LABEL')"
          :placeholder="$t('TEAMS_SETTINGS.FORM.NAME.PLACEHOLDER')"
          :message-type="v$.title.$error ? 'error' : 'info'"
          :message="v$.title.$error ? v$.title.$errors[0].$message : ''"
          @blur="v$.title.$touch"
        />
        <div class="absolute top-[1.75rem] start-0">
          <Popover align="start" disable-mobile-view>
            <NextButton
              type="button"
              variant="ghost"
              color="slate"
              class="text-lg !size-[2.5rem] !p-0 ltr:!rounded-r-none rtl:!rounded-l-none"
            >
              <EmojiIcon
                v-if="state.icon"
                :value="state.icon"
                :color="state.iconColor"
                class="size-5 text-xl !leading-5"
              />
              <Icon v-else icon="i-lucide-smile-plus " class="size-4" />
            </NextButton>
            <template #content="{ hide }">
              <EmojiIconPicker
                class="!static !shadow-none !outline-none"
                :value="state.icon"
                :color="state.iconColor"
                show-remove-button
                @select="
                  event => {
                    onSelectIcon(event);
                    hide();
                  }
                "
                @color-change="onColorChange"
                @remove="
                  () => {
                    onRemoveIcon();
                    hide();
                  }
                "
              />
            </template>
          </Popover>
        </div>
      </div>
      <FormInput
        v-model="state.description"
        class="sm:pb-4 sm:[&>label]:leading-6 sm:[&>label]:mb-0"
        custom-input-class="!rounded-md"
        name="description"
        :label="$t('TEAMS_SETTINGS.FORM.DESCRIPTION.LABEL')"
        :placeholder="$t('TEAMS_SETTINGS.FORM.DESCRIPTION.PLACEHOLDER')"
        :message-type="v$.description.$error ? 'error' : 'info'"
        :message="
          v$.description.$error ? v$.description.$errors[0].$message : ''
        "
        @blur="v$.description.$touch"
      />
      <div class="w-full flex items-center gap-2">
        <input v-model="state.allowAutoAssign" type="checkbox" :value="true" />
        <label for="conversation_creation">
          {{ $t('TEAMS_SETTINGS.FORM.AUTO_ASSIGN.LABEL') }}
        </label>
      </div>
      <div
        v-if="!editing"
        class="flex flex-row justify-end gap-2 py-2 px-0 w-full"
      >
        <div class="w-full">
          <NextButton
            type="submit"
            :label="submitButtonText"
            :disabled="v$.title.$invalid || submitInProgress"
            :is-loading="submitInProgress"
          />
        </div>
      </div>
    </form>
    <SaveBar
      v-if="editing && !formSave.managed"
      :has-changes="formSave.hasChanges.value"
      :saving="formSave.saving.value"
      :error="formSave.error.value"
      @save="formSave.save"
      @discard="formSave.discard"
    />
  </div>
</template>
