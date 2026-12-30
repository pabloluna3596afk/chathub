<script setup>
import { computed, ref } from 'vue';
import CalendarBooking from 'dashboard/api/integrations/calendarBooking';
import StepProgress from 'dashboard/components/ui/StepProgress.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CalendarConnectionSettings from './CalendarConnectionSettings.vue';

const props = defineProps({
  setup: { type: Object, required: true },
  connected: Boolean,
  state: { type: Object, required: true },
});
const emit = defineEmits(['updated', 'hours', 'dismiss']);
const business = ref('clinic');
const busy = ref(false);
const error = ref(false);
const step = computed(() => {
  if (!props.setup.business_type) return 1;
  return props.connected ? 3 : 2;
});
const start = async value => {
  busy.value = true;
  error.value = false;
  try {
    await CalendarBooking.start(value);
    emit('updated');
  } catch {
    error.value = true;
  } finally {
    busy.value = false;
  }
};
</script>

<template>
  <section class="flex flex-col gap-3 rounded-xl bg-n-alpha-1 p-3.5">
    <h2 class="text-heading-2 text-n-slate-12">
      {{ $t('APPOINTMENTS_SETUP.GET_STARTED') }}
    </h2>
    <StepProgress
      :steps="[
        $t('APPOINTMENTS_SETUP.BUSINESS'),
        $t('APPOINTMENTS_SETUP.CONNECTION'),
        $t('APPOINTMENTS_SETUP.REVIEW_HOURS'),
      ]"
      :current="step"
    />
    <p v-if="error" role="alert" class="m-0 text-body-main text-n-ruby-11">
      {{ $t('APPOINTMENTS_SETUP.SAVE_ERROR') }}
    </p>
    <template v-if="step === 1">
      <div class="grid grid-cols-2 gap-2">
        <Button
          v-for="kind in ['clinic', 'salon', 'sales', 'spaces']"
          :key="kind"
          type="button"
          intent="secondary"
          class="justify-start"
          :is-selected="business === kind"
          :label="$t(`APPOINTMENTS_SETUP.${kind.toUpperCase()}`)"
          :aria-pressed="business === kind"
          @click="business = kind"
        />
      </div>
      <p class="m-0 text-body-main text-n-slate-11">
        {{ $t('APPOINTMENTS_SETUP.SETUP_HELP') }}
      </p>
      <div class="flex flex-wrap justify-end gap-2">
        <Button
          type="button"
          intent="secondary"
          :label="$t('APPOINTMENTS_SETUP.BLANK')"
          :disabled="busy"
          @click="start('blank')"
        /><Button
          type="button"
          intent="primary"
          :label="$t('APPOINTMENTS_SETUP.CONTINUE')"
          :is-loading="busy"
          @click="start(business)"
        />
      </div>
    </template>
    <CalendarConnectionSettings
      v-else-if="step === 2"
      :state="state"
      @retry="emit('updated')"
      @updated="emit('updated')"
    />
    <Button
      v-else
      type="button"
      intent="primary"
      class="self-end"
      :label="$t('APPOINTMENTS_SETUP.REVIEW_HOURS')"
      @click="emit('hours')"
    />
    <Button
      type="button"
      intent="link"
      class="self-start"
      :label="$t('APPOINTMENTS_SETUP.LATER')"
      @click="emit('dismiss')"
    />
  </section>
</template>
