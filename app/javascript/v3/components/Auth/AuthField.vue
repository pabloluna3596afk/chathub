<script setup>
import { computed, ref } from 'vue';
import Input from 'dashboard/components-next/input/Input.vue';
import AuthFeedback from './AuthFeedback.vue';
import {
  AUTH_FIELD_CLASS,
  AUTH_LABEL_CLASS,
  AUTH_COMPACT_LABEL_CLASS,
} from './authStyles';

const props = defineProps({
  id: { type: String, required: true },
  label: { type: String, required: true },
  type: { type: String, default: 'text' },
  error: { type: String, default: '' },
  describedby: { type: String, default: '' },
  compact: Boolean,
});
defineOptions({ inheritAttrs: false });
const model = defineModel({ type: String, required: true });
const visible = ref(false);
const inputType = computed(() =>
  props.type === 'password' && visible.value ? 'text' : props.type
);
const description = computed(
  () =>
    [props.describedby, props.error && `${props.id}-error`]
      .filter(Boolean)
      .join(' ') || undefined
);
</script>

<template>
  <div class="relative" :class="compact ? 'space-y-[0.3125rem]' : 'space-y-2'">
    <label
      :for="id"
      :class="compact ? AUTH_COMPACT_LABEL_CLASS : AUTH_LABEL_CLASS"
      >{{ label }}</label
    >
    <div class="relative">
      <Input
        v-if="compact"
        v-bind="$attrs"
        :id="id"
        v-model="model"
        :type="inputType"
        :aria-label="label"
        :custom-input-class="{ '!pe-9': type === 'password' }"
        :message-type="error ? 'error' : 'info'"
        :aria-invalid="Boolean(error)"
        :aria-describedby="description"
      />
      <input
        v-else
        v-bind="$attrs"
        :id="id"
        v-model="model"
        :type="inputType"
        :aria-label="label"
        :class="[
          AUTH_FIELD_CLASS,
          { 'pe-14': type === 'password', '!border-n-ruby-11': error },
        ]"
        :aria-invalid="Boolean(error)"
        :aria-describedby="description"
      />
      <button
        v-if="type === 'password'"
        type="button"
        :class="compact ? 'w-9 text-n-ink-3 hover:text-n-ink' : 'w-12'"
        class="absolute inset-y-0 end-0 inline-flex items-center justify-center rounded-ctl focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
        :aria-label="
          visible ? $t('LOGIN.PASSWORD.HIDE') : $t('LOGIN.PASSWORD.SHOW')
        "
        :aria-pressed="visible"
        @click="visible = !visible"
      >
        <span
          :class="[
            visible ? 'i-lucide-eye-off' : 'i-lucide-eye',
            compact ? 'size-3.5' : 'size-5',
          ]"
          aria-hidden="true"
        />
      </button>
    </div>
    <AuthFeedback v-if="error" :id="`${id}-error`" error>
      {{ error }}
    </AuthFeedback>
    <!-- After the input so tabbing goes from one field to the next. -->
    <p
      v-if="$slots.aside"
      class="absolute end-0 top-0 !m-0 flex h-6 items-center text-ctl"
    >
      <slot name="aside" />
    </p>
  </div>
</template>
