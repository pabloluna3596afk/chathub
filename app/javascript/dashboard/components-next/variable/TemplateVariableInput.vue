<script setup>
import {
  computed,
  onBeforeUnmount,
  onMounted,
  onUpdated,
  ref,
  useAttrs,
  useId,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { NATIVE_SCROLLBAR_CLASS } from 'dashboard/helper/nativeScrollbar';
import {
  EditorState,
  EditorView,
  buildEditor,
  buildMessageSchema,
} from '@chatwoot/prosemirror-schema';
import { suggestionsPlugin } from '@chatwoot/prosemirror-schema/src/mentions/plugin';
import { triggerBeforeCaret } from 'dashboard/helper/editorSuggestions';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import VariablePicker from 'dashboard/components-next/variable-picker/VariablePicker.vue';
import {
  withVariableSchema,
  plainVariableDocument,
  tokenizeVariables,
  variableText,
} from './variableDocument';
import { variableNodeView } from './variablePresentation';

const props = defineProps({
  modelValue: { type: String, default: '' },
  label: { type: String, default: '' },
  placeholder: { type: String, default: '' },
  message: { type: String, default: '' },
  surface: { type: String, default: 'message' },
  filter: { type: Function, default: () => true },
  bindings: { type: Array, default: null },
  multiline: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  maxLength: { type: Number, default: null },
  showInsert: { type: Boolean, default: true },
  showCharacterCount: { type: Boolean, default: false },
});
const emit = defineEmits(['update:modelValue', 'focus', 'blur']);
defineOptions({ inheritAttrs: false });
const { t, te, locale } = useI18n();
const attrs = useAttrs();
const containerAttrs = computed(() =>
  Object.fromEntries(
    Object.entries(attrs).filter(
      ([name]) => name === 'class' || name.startsWith('data-')
    )
  )
);
const id = useId();
const editor = ref(null);
const root = ref(null);
const trigger = ref(null);
const searchKey = ref('');
const caretPosition = ref(null);
const catalog =
  props.bindings === null
    ? useTemplateBindings(() => props.surface)
    : { bindings: computed(() => props.bindings) };
const chipBindings = computed(() => props.bindings || catalog.bindings.value);
const catalogReady = computed(
  () => !catalog.status || catalog.status.value === 'ready'
);
const schema = withVariableSchema(buildMessageSchema([], []));
const editorAttributes = () =>
  Object.fromEntries(
    Object.entries({
      id: attrs.id || id,
      role: 'textbox',
      'aria-label': attrs['aria-label'] || props.label || props.placeholder,
      'aria-labelledby': props.label ? `${id}-label` : attrs['aria-labelledby'],
      'aria-describedby': props.message
        ? `${id}-message`
        : attrs['aria-describedby'],
      'aria-invalid': props.message ? 'true' : attrs['aria-invalid'] || 'false',
      'aria-multiline': String(props.multiline),
      class: `text-ctl text-n-slate-12 [&_.ProseMirror-separator]:!inline ${NATIVE_SCROLLBAR_CLASS}`,
    }).filter(([, value]) => value !== undefined)
  );
let view;
const nodeViews = () => ({
  variable: variableNodeView({
    bindings: chipBindings.value,
    ready: catalogReady.value,
    t,
    te,
    removable: !props.multiline,
    disabled: props.disabled,
  }),
});
const focus = () => view.focus();
const insertVariable = expression => {
  const transaction = trigger.value
    ? view.state.tr.insertText(expression, trigger.value.from, trigger.value.to)
    : view.state.tr.insertText(expression);
  trigger.value = null;
  view.dispatch(transaction);
  view.focus();
};
const updateTrigger = args => {
  trigger.value = { from: args.range.from, to: args.view.state.selection.from };
  searchKey.value = args.view.state.doc.textBetween(
    args.range.from + 2,
    args.view.state.selection.from
  );
  const coords = args.view.coordsAtPos(args.view.state.selection.from);
  caretPosition.value = {
    top: coords.top - root.value.getBoundingClientRect().top,
    height: coords.bottom - coords.top,
  };
};
const createState = text =>
  EditorState.create({
    doc: plainVariableDocument(schema, text),
    plugins: buildEditor({
      schema,
      placeholder: props.placeholder,
      enabledMenuOptions: [],
      plugins: [
        suggestionsPlugin({
          matcher: triggerBeforeCaret('{{'),
          suggestionClass: '',
          onEnter: updateTrigger,
          onChange: updateTrigger,
          onExit: () => {
            trigger.value = null;
          },
        }),
      ],
    }),
  });
onMounted(() => {
  view = new EditorView(editor.value, {
    state: createState(props.modelValue),
    editable: () => !props.disabled,
    attributes: editorAttributes(),
    nodeViews: nodeViews(),
    dispatchTransaction: transaction => {
      if (!view.composing) tokenizeVariables(transaction);
      const value = variableText(transaction.doc);
      if (
        transaction.docChanged &&
        props.maxLength !== null &&
        value.length > props.maxLength
      )
        return;
      view.updateState(view.state.apply(transaction));
      if (transaction.docChanged) emit('update:modelValue', value);
    },
    clipboardTextSerializer: slice =>
      slice.content.textBetween(
        0,
        slice.content.size,
        '\n',
        node => node.attrs.expression || '\n'
      ),
    handlePaste: (_view, event) => {
      const text = event.clipboardData.getData('text/plain');
      view.dispatch(
        view.state.tr.insertText(
          props.multiline ? text : text.replace(/[\r\n]+/g, ' ')
        )
      );
      return true;
    },
    handleKeyDown: (_view, event) => {
      if (event.key !== 'Enter' || event.isComposing || trigger.value)
        return false;
      if (props.multiline) view.dispatch(view.state.tr.insertText('\n'));
      return true;
    },
    handleDOMEvents: {
      focus: (_view, event) => {
        emit('focus', event);
        return false;
      },
      blur: (_view, event) => {
        emit('blur', event);
        return false;
      },
    },
  });
});
watch(
  () => props.modelValue,
  value => {
    if (view && value !== variableText(view.state.doc))
      view.updateState(createState(value));
  }
);
onUpdated(() => view?.setProps({ attributes: editorAttributes() }));
watch([chipBindings, catalogReady, locale, () => props.disabled], () => {
  view?.setProps({
    nodeViews: nodeViews(),
    attributes: editorAttributes(),
  });
});
onBeforeUnmount(() => view?.destroy());
defineExpose({ focus, insertVariable });
</script>

<template>
  <div ref="root" v-bind="containerAttrs" class="relative min-w-0">
    <label
      v-if="label"
      :id="`${id}-label`"
      :for="$attrs.id || id"
      class="mb-1.5 block text-ctl text-n-slate-12"
      @click="focus"
    >
      {{ label }}
    </label>
    <div
      class="relative min-w-0 rounded-lg border border-n-weak bg-n-solid-1 focus-within:border-n-brand"
      :class="{ 'opacity-50': disabled }"
    >
      <div
        ref="editor"
        class="[&_.ProseMirror-menubar]:!hidden [&_.ProseMirror-menubar-wrapper]:!gap-0 [&_.ProseMirror]:!m-0 [&_.ProseMirror]:!border-0 [&_.ProseMirror]:!text-[0.8125rem] [&_.ProseMirror]:!leading-5 [&_.ProseMirror]:!outline-none [&_.ProseMirror]:!shadow-none [&_.ProseMirror_p]:!m-0 [&_.ProseMirror_p]:!leading-5"
        :class="
          multiline
            ? '[&_.ProseMirror]:!min-h-32 [&_.ProseMirror]:!p-3 [&_.ProseMirror]:!whitespace-pre-wrap'
            : '[&_.ProseMirror]:!min-h-[1.875rem] [&_.ProseMirror]:!max-h-24 [&_.ProseMirror]:overflow-auto [&_.ProseMirror]:!py-[0.3125rem] [&_.ProseMirror]:!ps-3 [&_.ProseMirror]:!pe-9 [&_.ProseMirror]:!whitespace-pre'
        "
      />
      <div
        v-if="showInsert || $slots.insert || showCharacterCount"
        :class="
          multiline
            ? 'flex items-center justify-between gap-2 border-t border-n-weak p-1.5'
            : ''
        "
      >
        <slot name="insert">
          <VariablePicker
            v-if="showInsert"
            presentation="insert"
            :show-label="multiline"
            :surface="surface"
            :bindings="bindings"
            :filter="filter"
            :disabled="disabled"
            :class="
              multiline
                ? '!w-auto'
                : 'absolute end-0 top-0 !w-8 [&_button[aria-haspopup=listbox]]:!size-8'
            "
            @select="insertVariable($event.expression)"
          />
        </slot>
        <span
          v-if="showCharacterCount && maxLength !== null"
          class="ms-auto block px-2.5 py-1 text-end text-xs text-n-slate-11"
        >
          {{ modelValue.length }} / {{ maxLength }}
        </span>
      </div>
    </div>
    <VariablePicker
      v-if="trigger"
      presentation="caret"
      :surface="surface"
      :bindings="bindings"
      :filter="filter"
      :caret-position="caretPosition"
      :search-key="searchKey"
      @select="insertVariable($event.expression)"
      @close="trigger = null"
      @remove-trigger="
        view.dispatch(view.state.tr.delete(trigger.from, trigger.to));
        trigger = null;
      "
    />
    <p
      v-if="message"
      :id="`${id}-message`"
      class="m-0 mt-1 text-xs text-n-ruby-11"
      role="alert"
    >
      {{ message }}
    </p>
  </div>
</template>
