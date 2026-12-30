import { computed, inject, provide, toValue } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { formatSaleAmount } from 'dashboard/helper/saleAmount';

const SALE_AMOUNT_LOCALE = Symbol('saleAmountLocale');

export const useSaleAmount = accountId => {
  const { locale } = useI18n();
  let amountLocale = inject(SALE_AMOUNT_LOCALE, locale);
  if (accountId !== undefined) {
    const store = useStore();
    amountLocale = computed(
      () =>
        store.getters['accounts/getAccount']?.(toValue(accountId))?.locale ||
        locale.value
    );
    provide(SALE_AMOUNT_LOCALE, amountLocale);
  }
  const money = (amount, currency = 'USD') =>
    formatSaleAmount(amount, currency, amountLocale.value).text;

  return { amountLocale, money };
};
