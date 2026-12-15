<script setup>
import { useI18n } from 'vue-i18n';

defineProps({ product: { type: Object, required: true } });
const { t } = useI18n();
const label = (name, params) =>
  t(`CAPTAIN.ASSISTANTS.SETTINGS.SHOPIFY_CATALOG.${name}`, params);
</script>

<template>
  <article
    class="flex min-w-0 flex-col gap-3 rounded-xl border border-n-weak p-4"
  >
    <div class="flex min-w-0 items-start gap-3">
      <img
        v-if="product.image_url"
        :src="product.image_url"
        :alt="product.title"
        width="64"
        height="64"
        loading="lazy"
        class="size-16 shrink-0 rounded-md object-cover"
      />
      <div class="min-w-0 flex-1">
        <h4 class="m-0 break-words text-heading-3 text-n-slate-12">
          {{ product.title }}
        </h4>
        <a
          :href="product.url"
          target="_blank"
          rel="noopener noreferrer"
          class="block break-all text-sm text-n-blue-11 underline focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand [@media(hover:none)]:flex [@media(hover:none)]:min-h-11 [@media(hover:none)]:min-w-11 [@media(hover:none)]:items-center"
        >
          <span>{{ product.url }}</span>
        </a>
        <p
          v-if="product.product_type"
          class="m-0 text-body-main text-n-slate-11"
        >
          {{ product.product_type }}
        </p>
      </div>
    </div>
    <p
      v-if="product.description"
      class="m-0 break-words text-body-main text-n-slate-11"
    >
      {{ product.description }}
    </p>
    <p
      v-if="product.collections.length"
      class="m-0 break-words text-body-main text-n-slate-11"
    >
      {{
        label('COLLECTIONS', {
          values: product.collections
            .map(collection => collection.title)
            .join(', '),
        })
      }}
    </p>
    <p
      v-if="product.tags.length"
      class="m-0 break-words text-body-main text-n-slate-11"
    >
      {{ label('TAGS', { values: product.tags.join(', ') }) }}
    </p>
    <ul class="m-0 flex list-none flex-col divide-y divide-n-weak p-0">
      <li
        v-for="variant in product.variants"
        :key="variant.id"
        class="flex min-w-0 flex-col gap-1 py-3 text-body-main"
      >
        <span class="break-words font-medium text-n-slate-12">{{
          variant.title
        }}</span>
        <p
          v-if="variant.options.length"
          class="m-0 break-words text-n-slate-11"
        >
          {{
            variant.options
              .map(option => `${option.name}: ${option.value}`)
              .join(', ')
          }}
        </p>
        <span v-if="variant.sku" class="break-all text-n-slate-11">{{
          label('SKU', { value: variant.sku })
        }}</span>
        <div
          class="flex flex-wrap items-center gap-2 text-n-slate-12 tabular-nums"
        >
          <span>{{ variant.price }} {{ variant.currency }}</span>
          <p
            v-if="Number(variant.compare_at_price) > Number(variant.price)"
            class="m-0 text-n-slate-11 line-through"
          >
            {{
              label('COMPARE_AT', {
                price: variant.compare_at_price,
                currency: variant.currency,
              })
            }}
          </p>
        </div>
        <span class="text-n-slate-11">{{
          label(variant.available ? 'AVAILABLE' : 'UNAVAILABLE')
        }}</span>
        <p
          v-if="variant.inventory_quantity !== null"
          class="m-0 text-n-slate-11 tabular-nums"
        >
          {{ label('INVENTORY', { count: variant.inventory_quantity }) }}
        </p>
      </li>
    </ul>
    <p class="m-0 text-sm text-n-slate-11">{{ label('PRICE_NOTE') }}</p>
  </article>
</template>
