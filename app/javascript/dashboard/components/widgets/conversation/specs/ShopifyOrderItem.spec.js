import { mount } from '@vue/test-utils';
import { withFullI18n } from 'test-i18n';
import ShopifyOrderItem from '../ShopifyOrderItem.vue';

const i18n = withFullI18n('es');
const order = {
  id: 1048,
  name: '#1048',
  admin_url: 'https://casa-del-cacao.myshopify.com/admin/orders/1048',
  created_at: '2026-12-08T15:30:00Z',
  total_price: '86.50',
  currency: 'USD',
  financial_status: 'paid',
  fulfillment_status: 'fulfilled',
};

describe('ShopifyOrderItem', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'es';
  });

  it('formats dates and money in the active language and responds to changes', async () => {
    const wrapper = mount(ShopifyOrderItem, { props: { order } });
    expect(wrapper.text()).toContain('8 dic 2026');
    expect(wrapper.text()).toContain('86,50');
    expect(wrapper.text()).toContain('Pagado');
    expect(wrapper.text()).toContain('Completado');
    expect(wrapper.text()).not.toContain('Dec');

    i18n.global.locale.value = 'en';
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Dec 8, 2026');
    expect(wrapper.text()).toContain('$86.50');
    expect(wrapper.text()).toContain('Paid');
    expect(wrapper.text()).toContain('Fulfilled');
  });

  it.each([
    ['pending', 'Pendientes'],
    ['authorized', 'Autorizado'],
    ['partially_paid', 'Pagado parcialmente'],
    ['paid', 'Pagado'],
    ['partially_refunded', 'Reembolsado parcialmente'],
    ['refunded', 'Reembolsado'],
    ['voided', 'Anulado'],
    ['expired', 'Caducado'],
  ])('translates the %s payment status into Spanish', (status, label) => {
    const wrapper = mount(ShopifyOrderItem, {
      props: { order: { ...order, financial_status: status } },
    });
    expect(wrapper.text()).toContain(label);
  });

  it.each([
    ['fulfilled', 'Completado'],
    ['partial', 'Completado parcialmente'],
    ['restocked', 'Repuesto'],
  ])('translates the %s fulfillment status into Spanish', (status, label) => {
    const wrapper = mount(ShopifyOrderItem, {
      props: { order: { ...order, fulfillment_status: status } },
    });
    expect(wrapper.text()).toContain(label);
  });

  it('keeps a missing fulfillment status hidden', () => {
    const wrapper = mount(ShopifyOrderItem, {
      props: { order: { ...order, fulfillment_status: null } },
    });
    expect(wrapper.text()).not.toContain('Completado');
    expect(wrapper.text()).not.toContain('Sin Completar');
  });
});
