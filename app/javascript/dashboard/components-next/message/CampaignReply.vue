<script setup>
import WhatsappTemplateContent from './bubbles/WhatsappTemplateContent.vue';

defineProps({ reply: { type: Object, required: true } });
</script>

<template>
  <details class="group/campaign mb-2 rounded-lg" data-campaign-reply>
    <summary
      class="list-none cursor-pointer rounded-lg border-s-[0.1875rem] px-3 py-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      :class="
        reply.kind === 'possible'
          ? 'border-n-slate-7 bg-n-slate-3'
          : 'border-n-blue-9 bg-n-blue-2'
      "
    >
      <span
        class="flex items-center gap-2 mb-1"
        :class="
          reply.kind === 'possible' ? 'text-n-slate-11' : 'text-n-blue-11'
        "
      >
        <span
          class="i-lucide-megaphone size-[0.9375rem] shrink-0"
          aria-hidden="true"
        />
        <span class="min-w-0 break-words">
          <template v-if="reply.kind === 'possible'"
            >{{ $t('CONVERSATION.CAMPAIGN_REPLY.POSSIBLE') }}{{ ' ' }}
          </template>
          <strong :class="reply.kind === 'possible' ? 'text-n-slate-12' : ''">{{
            reply.title
          }}</strong>
        </span>
      </span>
      <span
        class="block line-clamp-2 whitespace-pre-wrap text-n-slate-11 group-open/campaign:hidden"
        >{{ reply.content }}</span
      >
    </summary>
    <WhatsappTemplateContent
      class="px-3 pt-3"
      :content="reply.content"
      :template="reply.template"
      :attachments="reply.attachments"
    />
  </details>
</template>
