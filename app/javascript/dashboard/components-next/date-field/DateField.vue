<script setup>
import { computed, ref, watch, nextTick, getCurrentInstance } from 'vue';
import { useI18n } from 'vue-i18n';
import { useNow } from '@vueuse/core';
import { formatInTimeZone } from 'date-fns-tz';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import Button from 'next/button/Button.vue';
import Input from 'next/input/Input.vue';

const props = defineProps({
  compact: { type: Boolean, default: false },
  id: { type: String, default: '' },
  message: { type: String, default: '' },
  help: { type: String, default: '' },
  hasError: { type: Boolean, default: false },
  modelValue: { type: String, default: '' },
  label: { type: String, default: '' },
  min: { type: String, default: '' },
  timezone: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  editable: { type: Boolean, default: false },
});
const emit = defineEmits(['update:modelValue']);
const { locale, t } = useI18n();
const KEYBOARD_DAY_OFFSETS = {
  ArrowLeft: -1,
  ArrowRight: 1,
  ArrowUp: -7,
  ArrowDown: 7,
};
const open = ref(false);
const calendar = ref(null);
const systemDate = ref(null);
const typedDate = ref('');
const invalidDate = ref(false);
const { uid } = getCurrentInstance();
const uniqueId = computed(() => props.id || `date-${uid}`);
const focusedDate = ref('');
const dateLabel = value =>
  new Intl.DateTimeFormat(locale.value, { dateStyle: 'full' }).format(
    new Date(`${value}T12:00:00`)
  );
const now = useNow({ interval: 1000 });
const month = ref(new Date(now.value.getFullYear(), now.value.getMonth(), 1));
const dateValue = date =>
  `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
const todayValue = computed(() =>
  props.timezone
    ? formatInTimeZone(now.value, props.timezone, 'yyyy-MM-dd')
    : dateValue(now.value)
);
watch(open, async value => {
  if (!value) return;
  const selected = props.modelValue || todayValue.value;
  focusedDate.value = props.min && selected < props.min ? props.min : selected;
  const [focusYear, focusMonth] = focusedDate.value.split('-').map(Number);
  month.value = new Date(focusYear, focusMonth - 1, 1);
  await nextTick();
  calendar.value?.querySelector(`[data-date="${focusedDate.value}"]`)?.focus();
});
const displayValue = computed(() => {
  if (!props.modelValue)
    return locale.value.startsWith('en') ? 'mm/dd/yyyy' : 'dd/mm/aaaa';
  const [year, number, day] = props.modelValue.split('-');
  return locale.value.startsWith('en')
    ? `${number}/${day}/${year}`
    : `${day}/${number}/${year}`;
});
const monthLabel = computed(() =>
  new Intl.DateTimeFormat(locale.value, {
    month: 'long',
    year: 'numeric',
  }).format(month.value)
);
const weekdays = computed(() =>
  Array.from({ length: 7 }, (_, index) =>
    new Intl.DateTimeFormat(locale.value, { weekday: 'short' }).format(
      new Date(2023, 0, 1 + index)
    )
  )
);
const days = computed(() => {
  const year = month.value.getFullYear();
  const number = month.value.getMonth();
  const offset = month.value.getDay();
  const count = new Date(year, number + 1, 0).getDate();
  return Array.from({ length: offset + count }, (_, index) =>
    index < offset
      ? null
      : dateValue(new Date(year, number, index - offset + 1))
  );
});
const moveMonth = offset => {
  month.value = new Date(
    month.value.getFullYear(),
    month.value.getMonth() + offset,
    1
  );
};
const onDateKeydown = async event => {
  if (!(event.key in KEYBOARD_DAY_OFFSETS)) return;
  event.preventDefault();
  event.stopPropagation();
  const date = new Date(`${event.target.dataset.date}T12:00:00`);
  const direction =
    event.target.closest('[dir]')?.getAttribute('dir') ||
    document.querySelector('#app[dir]')?.getAttribute('dir');
  const isRtl = direction === 'rtl';
  const horizontal = ['ArrowLeft', 'ArrowRight'].includes(event.key);
  const offset =
    KEYBOARD_DAY_OFFSETS[event.key] * (isRtl && horizontal ? -1 : 1);
  date.setDate(date.getDate() + offset);
  const value = dateValue(date);
  if (props.min && value < props.min) return;
  focusedDate.value = value;
  month.value = new Date(date.getFullYear(), date.getMonth(), 1);
  await nextTick();
  calendar.value?.querySelector(`[data-date="${value}"]`)?.focus();
};
const selectDate = (value, close) => {
  emit('update:modelValue', value);
  close(true);
};
const writeDate = close => {
  const input = typedDate.value.trim();
  let value = input;
  const parts = input.match(/^(\d{2})\/(\d{2})\/(\d{4})$/);
  if (parts) {
    const [, first, second, year] = parts;
    value = locale.value.startsWith('en')
      ? `${year}-${first}-${second}`
      : `${year}-${second}-${first}`;
  }
  const parsed = new Date(`${value}T12:00:00`);
  invalidDate.value =
    !/^\d{4}-\d{2}-\d{2}$/.test(value) ||
    Number.isNaN(parsed.getTime()) ||
    dateValue(parsed) !== value ||
    Boolean(props.min && value < props.min);
  if (!invalidDate.value) selectDate(value, close);
};
watch(open, () => {
  typedDate.value = props.modelValue ? displayValue.value : '';
  invalidDate.value = false;
});
</script>

<template>
  <div class="flex min-w-0 flex-col gap-1">
    <label
      v-if="label"
      :for="uniqueId"
      class="mb-0.5 text-heading-3 text-n-slate-12"
    >
      {{ label }}
    </label>
    <MenuPopover
      v-model:open="open"
      align="start"
      :max-height="Number.POSITIVE_INFINITY"
      panel-class="w-[21.25rem] sm:w-72 max-w-[calc(100vw-2rem)]"
      :label="label"
    >
      <template #trigger="{ toggle }">
        <button
          :id="uniqueId"
          type="button"
          :aria-describedby="
            [
              $attrs['aria-describedby'],
              help ? `${uniqueId}-help` : '',
              message ? `${uniqueId}-message` : '',
            ]
              .filter(Boolean)
              .join(' ') || undefined
          "
          :aria-invalid="hasError || undefined"
          :disabled="disabled"
          :aria-label="label"
          :aria-expanded="open"
          aria-haspopup="dialog"
          class="flex w-full items-center gap-2 rounded-lg px-3 text-n-slate-12 outline outline-1 outline-offset-[-1px] outline-n-weak hover:outline-n-slate-6 focus:outline-n-brand disabled:opacity-50"
          :class="
            compact
              ? 'h-8 bg-ctl-raised text-ctl shadow-ctl-raised'
              : 'max-sm:!min-h-11 h-10 bg-n-alpha-black2 text-sm'
          "
          @click="toggle"
        >
          <span
            class="i-lucide-calendar shrink-0 text-n-slate-11"
            :class="compact ? 'order-2 ms-auto size-3.5' : 'size-4'"
          />
          <span class="truncate">{{ displayValue }}</span>
        </button>
      </template>
      <template #content="{ close }">
        <div ref="calendar" class="p-2">
          <div v-if="editable" class="mb-3 flex flex-col gap-1.5">
            <Input
              v-model="typedDate"
              :label="t('DATE_FIELD.TYPE_DATE')"
              :placeholder="
                locale.startsWith('en') ? 'mm/dd/yyyy' : 'dd/mm/aaaa'
              "
              :message="invalidDate ? t('DATE_FIELD.INVALID_DATE') : ''"
              :message-type="invalidDate ? 'error' : 'info'"
              @keydown.enter.prevent
              @enter="writeDate(close)"
              @change="writeDate(close)"
            />
            <input
              ref="systemDate"
              type="date"
              class="sr-only"
              tabindex="-1"
              :aria-label="t('DATE_FIELD.SYSTEM_PICKER')"
              :value="modelValue"
              :min="min"
              @change="selectDate($event.target.value, close)"
            />
            <Button
              type="button"
              intent="tertiary"
              :label="t('DATE_FIELD.SYSTEM_PICKER')"
              @click="systemDate.showPicker()"
            />
          </div>
          <div class="flex items-center justify-between gap-2 mb-2">
            <Button
              class="max-sm:!min-h-11 max-sm:!min-w-11"
              ghost
              slate
              xs
              icon="i-lucide-chevron-left"
              :aria-label="t('DATE_FIELD.PREVIOUS_MONTH')"
              @click="moveMonth(-1)"
            />
            <span
              aria-live="polite"
              class="text-sm font-medium text-n-slate-12"
            >
              {{ monthLabel }}
            </span>
            <Button
              class="max-sm:!min-h-11 max-sm:!min-w-11"
              ghost
              slate
              xs
              icon="i-lucide-chevron-right"
              :aria-label="t('DATE_FIELD.NEXT_MONTH')"
              @click="moveMonth(1)"
            />
          </div>
          <div class="grid grid-cols-7 sm:gap-1 text-center">
            <span
              v-for="day in weekdays"
              :key="day"
              class="text-xs text-n-slate-11 py-1"
            >
              {{ day }}
            </span>
            <template v-for="(value, index) in days" :key="value || index">
              <button
                v-if="value"
                type="button"
                :disabled="Boolean(min && value < min)"
                :data-date="value"
                :aria-label="dateLabel(value)"
                :tabindex="value === focusedDate ? 0 : -1"
                :aria-pressed="value === modelValue"
                :aria-current="value === todayValue ? 'date' : undefined"
                class="max-sm:!min-h-11 max-sm:!min-w-11 h-8 rounded-md text-sm disabled:opacity-30 disabled:cursor-not-allowed"
                :class="[
                  value === modelValue
                    ? 'bg-n-brand text-white'
                    : 'text-n-slate-12 hover:bg-n-alpha-2',
                  value === todayValue ? 'ring-1 ring-n-brand' : '',
                ]"
                @keydown="onDateKeydown"
                @focus="focusedDate = value"
                @click="selectDate(value, close)"
              >
                {{ Number(value.slice(-2)) }}
              </button>
              <span v-else />
            </template>
          </div>
        </div>
      </template>
    </MenuPopover>
    <p
      v-if="help"
      :id="`${uniqueId}-help`"
      class="mb-0 text-label-small text-n-slate-11 whitespace-pre-line break-words"
    >
      {{ help }}
    </p>
    <p
      v-if="message"
      :id="`${uniqueId}-message`"
      :role="hasError ? 'alert' : undefined"
      class="mb-0 text-label-small whitespace-pre-line break-words"
      :class="hasError ? 'text-n-ruby-9' : 'text-n-slate-11'"
    >
      {{ message }}
    </p>
  </div>
</template>
