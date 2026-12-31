<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import CalendarBooking from 'dashboard/api/integrations/calendarBooking';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import Button from 'dashboard/components-next/button/Button.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import DateField from 'dashboard/components-next/date-field/DateField.vue';

const props = defineProps({
  calendarId: { type: Number, required: true },
  resources: { type: Array, default: () => [] },
});
const { t, locale } = useI18n();
const { todayKey, weekBoundsIso, formatEventWhen, timezoneLabel } =
  useCalendarTime();
const request = useAbortableRequest();
const day = ref(todayKey());
const messages = ref([]);
const messageLog = ref(null);
const result = ref(null);
const selection = ref({});
const error = ref('');
const finished = ref(false);
watch(
  () => messages.value.length,
  async () => {
    await nextTick();
    if (messageLog.value)
      messageLog.value.scrollTop = messageLog.value.scrollHeight;
  }
);
const QUESTION_KEYS = {
  service: 'calendar_service_id',
  person: 'calendar_resource_id',
  place: 'calendar_place_id',
};
const options = computed(() => result.value?.options || []);
const slots = computed(() => result.value?.slots || []);
const reset = () => {
  request.abort();
  messages.value = [];
  result.value = null;
  selection.value = {};
  error.value = '';
  finished.value = false;
};
watch(day, reset);
const query = async (attributes = {}) => {
  error.value = '';
  const bounds = weekBoundsIso(day.value, 1);
  try {
    const response = await request.run(signal =>
      CalendarBooking.previewAI(
        {
          ...selection.value,
          ...attributes,
          calendar_id: props.calendarId,
          from: bounds.timeMin,
          to: bounds.timeMax,
        },
        { signal }
      )
    );
    if (!response) return;
    result.value = response.data;
    if (result.value.selection) selection.value = result.value.selection;
    let text;
    if (result.value.would_do) {
      text = result.value.would_do;
      finished.value = true;
    } else if (result.value.unavailable) {
      text = result.value.explanation;
    } else if (result.value.question) {
      text = t(
        `APPOINTMENTS_SETUP.TRIAL.QUESTION_${result.value.question.toUpperCase()}`
      );
    } else {
      text = t(
        `APPOINTMENTS_SETUP.${slots.value.length ? 'FREE_TIMES' : 'NO_TIMES'}`
      );
    }
    messages.value.push({ text, customer: false });
  } catch {
    error.value = t('APPOINTMENTS_SETUP.TRIAL.ERROR');
  }
};
const start = () => {
  reset();
  messages.value.push({
    text: t('APPOINTMENTS_SETUP.TRIAL.REQUEST'),
    customer: true,
  });
  query();
};
const choose = option => {
  selection.value[QUESTION_KEYS[result.value.question]] = option.id;
  messages.value.push({ text: option.name, customer: true });
  query();
};
const chooseSlot = slot => {
  messages.value.push({
    text: formatEventWhen(slot.start, locale.value),
    customer: true,
  });
  query({ start: slot.start });
};
const person = option => props.resources.find(item => item.id === option.id);
</script>

<template>
  <section
    class="flex min-w-0 flex-col gap-3 rounded-xl bg-n-alpha-1 p-3.5"
    data-testid="calendar-ai-trial"
  >
    <h3 class="m-0 text-heading-3 text-n-slate-12">
      {{ $t('APPOINTMENTS_SETUP.TRIAL.TITLE') }}
    </h3>
    <p class="m-0 text-body-main text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.TRIAL.HELP') }}
    </p>
    <DateField
      v-model="day"
      compact
      :min="todayKey()"
      :label="$t('APPOINTMENTS_SETUP.DAY')"
      :disabled="request.isPending.value"
    />
    <p class="m-0 text-xs text-n-slate-11">{{ timezoneLabel }}</p>
    <div
      v-if="messages.length"
      ref="messageLog"
      role="log"
      aria-live="polite"
      class="flex max-h-[28rem] flex-col gap-3 overflow-y-auto rounded-lg bg-n-background p-3.5"
    >
      <p
        v-for="(message, index) in messages"
        :key="index"
        class="m-0 max-w-[90%] whitespace-pre-line break-words rounded-lg px-3 py-2 text-body-main text-n-slate-12"
        :class="
          message.customer
            ? 'self-end bg-n-brand/10'
            : 'self-start bg-n-alpha-2'
        "
      >
        {{ message.text }}
      </p>
      <template v-if="!request.isPending.value && !finished && !error">
        <Button
          v-for="option in options"
          :key="option.id"
          type="button"
          intent="secondary"
          class="self-start"
          @click="choose(option)"
        >
          <Avatar
            v-if="result.question === 'person'"
            :name="option.name"
            :src="person(option)?.thumbnail || ''"
            :size="20"
            rounded-full
          />
          {{ option.name }}
        </Button>
        <Button
          v-for="slot in slots"
          :key="slot.start"
          type="button"
          intent="secondary"
          class="self-start"
          :label="formatEventWhen(slot.start, locale)"
          @click="chooseSlot(slot)"
        />
        <p
          v-if="result?.question && !options.length"
          class="m-0 text-body-main text-n-slate-11"
        >
          {{ $t('APPOINTMENTS_SETUP.TRIAL.EMPTY') }}
        </p>
      </template>
      <p
        v-if="request.isPending.value"
        role="status"
        class="m-0 text-body-main text-n-slate-11"
      >
        {{ $t('APPOINTMENTS_SETUP.LOADING_TIMES') }}
      </p>
    </div>
    <p v-if="error" role="alert" class="m-0 text-body-main text-n-ruby-11">
      {{ error }}
    </p>
    <p v-if="finished" role="status" class="m-0 text-body-main text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.TRIAL.DONE') }}
    </p>
    <Button
      type="button"
      intent="secondary"
      class="self-start"
      :disabled="request.isPending.value"
      :label="
        $t(
          messages.length
            ? 'APPOINTMENTS_SETUP.TRIAL.RESTART'
            : 'APPOINTMENTS_SETUP.TRIAL.START'
        )
      "
      @click="start"
    />
  </section>
</template>
