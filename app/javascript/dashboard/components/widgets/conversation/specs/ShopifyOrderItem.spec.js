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
  it.each([1, 3, 12])(
    'shows %i items with quantities, snapshot variants and original unit prices',
    async count => {
      const lineItems = Array.from({ length: count }, (_, index) => ({
        id: `line-${index}`,
        title: `Camisa de lino ${index}`,
        variant_title: 'M / Azul',
        quantity: 2,
        unit_price: '24.50',
        currency: 'USD',
      }));
      const wrapper = mount(ShopifyOrderItem, {
        props: { order: { ...order, line_items: lineItems } },
      });
      expect(wrapper.findAll('li')).toHaveLength(Math.min(count, 3));
      expect(wrapper.text()).toContain('M / Azul');
      expect(wrapper.text()).toContain('Cantidad: 2');
      expect(wrapper.text()).toContain('por unidad (sin descuentos)');
      if (count > 3) {
        await wrapper.get('button').trigger('click');
        expect(wrapper.findAll('li')).toHaveLength(count);
        expect(wrapper.get('button').attributes('aria-expanded')).toBe('true');
        await wrapper.get('button').trigger('click');
        expect(wrapper.findAll('li')).toHaveLength(3);
      } else {
        expect(wrapper.find('button').exists()).toBe(false);
      }
    }
  );

  it('handles an empty order and does not imply that variants are missing data', async () => {
    const wrapper = mount(ShopifyOrderItem, {
      props: { order: { ...order, line_items: [] } },
    });
    expect(wrapper.get('[role="status"]').text()).toContain('No hay artículos');
    await wrapper.setProps({
      order: {
        ...order,
        line_items: [
          {
            id: '1',
            title: 'Bufanda',
            variant_title: 'Default Title',
            quantity: 1,
            unit_price: '12',
            currency: 'USD',
          },
        ],
      },
    });
    expect(wrapper.text()).toContain('Bufanda');
    expect(wrapper.text()).not.toContain('Default Title');
  });

  it('removes a broken thumbnail and keeps item details in both languages', async () => {
    const wrapper = mount(ShopifyOrderItem, {
      props: {
        order: {
          ...order,
          line_items: [
            {
              id: '1',
              title: 'Vestido',
              image_url: 'https://cdn.shopify.com/example.jpg',
              quantity: 1,
              unit_price: '40',
              currency: 'USD',
            },
          ],
        },
      },
    });
    await wrapper.get('img').trigger('error');
    expect(wrapper.find('img').exists()).toBe(false);
    expect(wrapper.text()).toContain('Vestido');
    i18n.global.locale.value = 'en';
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Quantity: 1');
  });
});
