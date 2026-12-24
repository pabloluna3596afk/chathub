<script setup>
import { computed } from 'vue';
import 'highlight.js/styles/default.css';
import 'highlight.js/lib/common';
import NextButton from 'dashboard/components-next/button/Button.vue';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  script: {
    type: String,
    default: '',
  },
  lang: {
    type: String,
    default: 'javascript',
  },
  enableCodePen: {
    type: Boolean,
    default: false,
  },
  codepenTitle: {
    type: String,
    default: 'Chatwoot Codepen',
  },
});

const { t } = useI18n();

const scrubbedScript = computed(() => {
  // remove trailing and leading extra lines and not spaces
  const scrubbed = props.script.replace(/^\s*[\r\n]/gm, '');
  const lines = scrubbed.split('\n');

  // remove extra indentations
  const minIndent = lines.reduce((min, line) => {
    if (line.trim().length === 0) return min;
    const indent = line.match(/^\s*/)[0].length;
    return Math.min(min, indent);
  }, Infinity);

  return lines.map(line => line.slice(minIndent)).join('\n');
});

// A URL or a token: wrap it and keep the button at its side, never on top.
const isSingleLine = computed(
  () => !props.enableCodePen && !scrubbedScript.value.trim().includes('\n')
);

const codepenScriptValue = computed(() => {
  const lang = props.lang === 'javascript' ? 'js' : props.lang;
  return JSON.stringify({
    title: props.codepenTitle,
    private: true,
    [lang]: scrubbedScript.value,
  });
});

const onCopy = async e => {
  e.preventDefault();
  await copyTextToClipboard(scrubbedScript.value);
  useAlert(t('COMPONENTS.CODE.COPY_SUCCESSFUL'));
};
</script>

<template>
  <div
    class="text-left"
    :class="
      isSingleLine
        ? 'flex flex-row-reverse items-center gap-2 rounded-ctl bg-ctl-raised py-1 pe-1 ps-3 shadow-ctl-raised'
        : 'relative'
    "
  >
    <div
      class="flex items-center gap-1 rounded-lg"
      :class="
        isSingleLine
          ? 'shrink-0'
          : 'absolute top-1.5 backdrop-blur-sm ltr:right-1.5 rtl:left-1.5'
      "
    >
      <form
        v-if="enableCodePen"
        class="flex items-center"
        action="https://codepen.io/pen/define"
        method="POST"
        target="_blank"
      >
        <input type="hidden" name="data" :value="codepenScriptValue" />
        <NextButton
          slate
          xs
          type="submit"
          faded
          :label="t('COMPONENTS.CODE.CODEPEN')"
        />
      </form>
      <NextButton
        slate
        xs
        faded
        :label="t('COMPONENTS.CODE.BUTTON_TEXT')"
        @click="onCopy"
      />
    </div>
    <highlightjs
      v-if="script"
      :language="lang"
      :code="scrubbedScript"
      class="[&_code]:text-start dark:[&_.hljs-title]:text-n-ruby-11"
      :class="{
        'm-0 min-w-0 flex-1 !bg-transparent !p-0 [&_code]:!whitespace-pre-wrap [&_code]:!break-all [&_code]:!bg-transparent [&_code]:!p-0 [&_code]:!text-xs':
          isSingleLine,
      }"
    />
  </div>
</template>
