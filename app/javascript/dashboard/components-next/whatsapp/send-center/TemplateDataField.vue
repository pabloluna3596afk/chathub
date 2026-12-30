<script setup>
import Popover from 'dashboard/components-next/popover/Popover.vue';
import {
  CHAT_ACTION_MENU_SURFACE_CLASS,
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
} from 'dashboard/helper/chatActionMenu';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import { computed, inject, nextTick, ref, toValue, useId } from 'vue';
import { useI18n } from 'vue-i18n';
import { bindingForExpression } from 'dashboard/components-next/variable/variablePresentation';

const props = defineProps({
  unknown: { type: Boolean, default: false },
  value: { type: String, default: '' },
  expression: { type: String, default: '' },
  label: { type: String, required: true },
  placeholder: { type: String, default: '' },
  missing: { type: Boolean, default: false },
  attempted: { type: Boolean, default: false },
  options: { type: Array, default: () => [] },
  status: { type: String, default: 'ready' },
});
const emit = defineEmits(['change', 'select', 'advance', 'focus', 'leave']);
const { t } = useI18n();
const id = useId();
const input = ref(null);
const dialogTarget = inject('dialogPortalTarget', null);
const portalTarget = computed(
  () => input.value?.closest('dialog') || toValue(dialogTarget) || 'body'
);
const open = ref(false);
const active = ref(-1);
const popover = ref(null);
const menu = ref(null);
const selected = computed(() =>
  bindingForExpression(
    props.expression,
    props.options.filter(option => !option.disabled)
  )
);
const display = computed(() => {
  if (selected.value) return String(selected.value.value);
  // The parser keeps Liquid defaults while the server resolves the context.
  // Show the placeholder during that interval, never the expression itself.
  return props.expression.includes('{{') && props.value === props.expression
    ? ''
    : props.value;
});
const pending = computed(() => props.missing || !display.value.trim());
const query = ref('');
const fold = text =>
  String(text ?? '')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .toLowerCase();
const oneLine = text => String(text ?? '').replace(/\s*\n\s*/g, ' ');
const options = computed(() => [
  ...(query.value.trim()
    ? [
        {
          id: 'text',
          kind: 'text',
          value: t('WHATSAPP_TEMPLATES.SEND_CENTER.USE_TEXT', {
            text: query.value,
          }),
        },
      ]
    : []),
  ...props.options.filter(option =>
    fold(`${option.label} ${option.value} ${option.name || ''}`).includes(
      fold(query.value.trim())
    )
  ),
  ...(selected.value
    ? [
        {
          id: 'remove',
          kind: 'remove',
          value: t('WHATSAPP_TEMPLATES.SEND_CENTER.REMOVE_VALUE'),
        },
      ]
    : []),
]);
const close = () => {
  open.value = false;
  active.value = -1;
  popover.value?.hide();
};
const focus = event => {
  emit('focus', event);
  query.value = '';
};
const showMenu = () => {
  if (open.value) return;
  open.value = true;
  popover.value?.show();
};
const leave = event => {
  if (
    event.currentTarget.contains(event.relatedTarget) ||
    menu.value?.contains(event.relatedTarget) ||
    event.relatedTarget === input.value
  )
    return;
  close();
  emit('leave');
};
const update = event => {
  if (event.isComposing || event.target.composing) return;
  query.value = event.target.value;
  active.value = -1;
  showMenu(event);
  emit('change', event.target.value);
};
const choose = async option => {
  if (!option.disabled) {
    if (option.kind === 'text') emit('change', query.value);
    else if (option.kind === 'remove') emit('change', '');
    else emit('select', option.expression);
    close();
    await nextTick();
    input.value?.focus({ preventScroll: true });
  }
};
const keydown = async event => {
  if (event.isComposing || event.target.composing || event.keyCode === 229)
    return;
  if (event.key === 'Escape' && open.value) {
    event.preventDefault();
    event.stopPropagation();
    close();
    await nextTick();
    input.value?.focus({ preventScroll: true });
    return;
  }
  if (event.key === 'ArrowUp' && !open.value) return;
  if (['ArrowDown', 'ArrowUp'].includes(event.key)) {
    event.preventDefault();
    showMenu(event);
    const enabled = options.value
      .map((option, index) => (option.disabled ? -1 : index))
      .filter(index => index !== -1);
    const position = enabled.indexOf(active.value);
    active.value =
      event.key === 'ArrowDown'
        ? (enabled[(position + 1) % enabled.length] ?? -1)
        : (enabled[(position <= 0 ? enabled.length : position) - 1] ?? -1);
    await nextTick();
    document
      .getElementById(`${id}-option-${active.value}`)
      ?.scrollIntoView?.({ block: 'nearest' });
  }
  if (event.key === 'Enter') {
    event.preventDefault();
    if (open.value && active.value >= 0) choose(options.value[active.value]);
    else if (event.target.type === 'search' && query.value.trim())
      choose(options.value[0]);
    else {
      close();
      emit('advance', input.value);
    }
  }
  if (event.key === 'Tab') {
    close();
    if (!event.shiftKey) {
      event.preventDefault();
      emit('advance', input.value);
    }
  }
};
</script>

<template>
  <span
    class="relative inline-grid grid-cols-[minmax(0,1fr)] w-max max-w-full items-start rounded-md border px-1 align-baseline whitespace-normal focus-within:ring-1 focus-within:ring-n-blue-8"
    :class="[
      unknown
        ? 'border-solid border-n-amber-7 bg-n-amber-3 text-n-amber-12'
        : pending
          ? attempted
            ? 'border-solid border-n-ruby-9 bg-n-ruby-3 text-n-ruby-11'
            : 'border-dashed border-n-blue-7 bg-n-blue-3 text-n-blue-11'
          : 'border-solid border-n-blue-7 bg-n-blue-3 text-n-blue-11',
    ]"
    @focusout="leave"
  >
    <span
      aria-hidden="true"
      class="invisible col-start-1 row-start-1 whitespace-pre-wrap [overflow-wrap:anywhere] leading-5"
    >
      {{ display || placeholder }}{{ ' ' }}
    </span>
    <textarea
      ref="input"
      :value="display"
      rows="1"
      cols="1"
      spellcheck="false"
      autocomplete="off"
      data-template-field
      role="combobox"
      aria-autocomplete="list"
      aria-haspopup="listbox"
      :aria-label="t('VARIABLES.DATA_LABEL', { name: label })"
      :aria-expanded="open"
      :aria-controls="open ? `${id}-list` : undefined"
      :aria-activedescendant="
        open && active >= 0 ? `${id}-option-${active}` : undefined
      "
      :aria-invalid="pending && attempted"
      :aria-description="unknown ? t('VARIABLE_PICKER.UNKNOWN') : undefined"
      :placeholder="placeholder"
      class="reset-base col-start-1 row-start-1 !m-0 !h-full !min-h-0 w-full min-w-0 resize-none overflow-hidden whitespace-pre-wrap [overflow-wrap:anywhere] !appearance-none !rounded-none !border-0 !bg-transparent !p-0 !shadow-none ![outline:none] [font-size:inherit] [font-family:inherit] [font-weight:inherit] [font-style:inherit] [text-decoration:inherit] leading-5 !text-inherit"
      :class="
        unknown
          ? 'placeholder:!text-n-amber-12'
          : pending && attempted
            ? 'placeholder:!text-n-ruby-11'
            : 'placeholder:!text-n-blue-11'
      "
      @focus="focus"
      @click="showMenu"
      @input="update"
      @compositionstart="$event.target.composing = true"
      @compositionend="
        $event.target.composing = false;
        update($event);
      "
      @keydown="keydown"
    />
    <Popover
      ref="popover"
      :anchor="input"
      :portal-target="portalTarget"
      manual
      disable-mobile-view
      reposition-on-scroll
      :scroll-content="false"
      :show-content-border="false"
      :gap="6"
      align="start"
      :surface-class="CHAT_ACTION_MENU_SURFACE_CLASS"
      @hide="open = false"
    >
      <template #content>
        <div
          ref="menu"
          class="w-72 max-w-[calc(100vw-2rem)] p-1.5 font-inter text-sm font-normal not-italic text-n-slate-12"
          @mousedown.prevent
          @focusout="leave"
        >
          <SearchInput
            v-model="query"
            :clear-on-escape="false"
            :aria-label="t('WHATSAPP_TEMPLATES.SEND_CENTER.SEARCH_OR_TYPE')"
            :placeholder="t('WHATSAPP_TEMPLATES.SEND_CENTER.SEARCH_OR_TYPE')"
            @mousedown.stop
            @input="active = -1"
            @keydown="keydown"
          />
          <span
            :id="`${id}-list`"
            v-overlay-scrollbar
            role="listbox"
            :aria-label="label"
            class="block max-h-[min(10rem,30dvh)] overflow-y-auto overscroll-contain"
          >
            <span
              v-for="(option, index) in options"
              :id="`${id}-option-${index}`"
              :key="option.id"
              role="option"
              :aria-selected="active === index"
              :class="[
                CHAT_ACTION_MENU_ROW_CLASS,
                CHAT_ACTION_MENU_NEUTRAL_CLASS,
                active === index ? 'bg-n-alpha-2' : '',
              ]"
              @click="choose(option)"
            >
              <span
                v-if="option.label && option.label !== option.value"
                class="flex min-w-0 items-baseline gap-1.5"
              >
                <span
                  class="min-w-0 truncate text-sm font-420 text-n-slate-12"
                  >{{ oneLine(option.value) }}</span
                >
                <span aria-hidden="true" class="shrink-0 text-n-slate-9">{{
                  '·'
                }}</span>
                <span
                  class="max-w-[45%] shrink-0 truncate text-xs font-normal text-n-slate-10"
                  >{{ option.label }}</span
                >
              </span>
              <span
                v-else
                class="block whitespace-normal [overflow-wrap:anywhere]"
                >{{ option.value }}</span
              >
            </span>
            <span
              v-if="!options.length"
              class="block px-2 py-2 text-n-slate-11"
              >{{
                t(
                  status === 'error'
                    ? 'VARIABLE_PICKER.ERROR'
                    : status === 'loading'
                      ? 'VARIABLE_PICKER.LOADING'
                      : 'VARIABLE_PICKER.EMPTY'
                )
              }}</span
            >
          </span>
        </div>
      </template>
    </Popover>
  </span>
</template>
