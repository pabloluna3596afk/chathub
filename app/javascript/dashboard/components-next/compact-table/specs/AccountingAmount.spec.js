import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import AccountingAmount from '../AccountingAmount.vue';

describe('AccountingAmount', () => {
  it.each([
    ['1234567.89', 'USD', '$', '1,234,567.89'],
    ['-1234.50', 'USD', '$', '-1,234.50'],
    ['0', 'EUR', '€', '0.00'],
    ['125.60', 'BRL', 'R$', '125.60'],
  ])(
    'separates %s %s into a currency and aligned number',
    (amount, currency, symbol, number) => {
      const wrapper = mount(AccountingAmount, {
        props: { amount, currency },
        global: { plugins: [createI18n({ legacy: false, locale: 'en' })] },
      });
      expect(
        wrapper
          .findAll('span')
          .slice(1)
          .map(span => span.text())
      ).toEqual([symbol, number]);
    }
  );
});
