import { flushPromises, shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import { withFullI18n } from 'test-i18n';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ShopifyOrdersList from '../ShopifyOrdersList.vue';
import ShopifyOrderItem from '../ShopifyOrderItem.vue';

const { getOrders, getContact } = vi.hoisted(() => ({
  getOrders: vi.fn(),
  getContact: vi.fn(),
}));

vi.mock('dashboard/api/integrations/shopify', () => ({
  default: { getOrders },
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(getContact),
}));

withFullI18n('es');

describe('ShopifyOrdersList', () => {
  beforeEach(() => {
    getContact.mockReturnValue({ email: 'compras@example.com' });
  });

  it('explains the missing contact details without requesting orders', async () => {
    getContact.mockReturnValue({ email: null, phone_number: null });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1 },
    });
    await flushPromises();

    expect(wrapper.text()).toContain(
      'Añade un correo electrónico o un teléfono a este contacto'
    );
    expect(wrapper.text()).not.toContain('No se encontraron pedidos');
    expect(getOrders).not.toHaveBeenCalled();
  });

  it('distinguishes an empty search from missing contact details', async () => {
    getOrders.mockResolvedValue({ data: { orders: [] } });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1 },
    });
    await flushPromises();

    expect(wrapper.text()).toContain('No se encontraron pedidos');
    expect(wrapper.text()).not.toContain('Añade un correo');
  });

  it('shows readable candidates and requests only the selected customer', async () => {
    const customers = [
      {
        id: 'gid://shopify/Customer/1',
        displayName: 'Lucía Andrade',
        email: 'compras@example.com',
        phone: '+593999999991',
      },
      {
        id: 'gid://shopify/Customer/2',
        displayName: 'Mateo Salazar',
        email: 'compras@example.com',
        phone: null,
      },
    ];
    getOrders.mockRejectedValueOnce({ response: { data: { customers } } });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1 },
      global: { stubs: { Button: false } },
    });
    await flushPromises();

    const picker = wrapper.findComponent(ComboBox);
    expect(picker.props('options')).toEqual([
      {
        value: customers[0].id,
        label: 'Lucía Andrade · compras@example.com · +593999999991',
      },
      {
        value: customers[1].id,
        label: 'Mateo Salazar · compras@example.com',
      },
    ]);
    expect(wrapper.findComponent(Button).attributes('disabled')).toBeDefined();
    expect(wrapper.findComponent(ShopifyOrderItem).exists()).toBe(false);

    getOrders.mockResolvedValueOnce({ data: { orders: [{ id: 1048 }] } });
    picker.vm.$emit('update:modelValue', customers[1].id);
    await flushPromises();
    expect(
      wrapper.findComponent(Button).attributes('disabled')
    ).toBeUndefined();
    await wrapper.findComponent(Button).trigger('click');
    await flushPromises();

    expect(getOrders).toHaveBeenLastCalledWith(1, {
      customerId: customers[1].id,
      signal: expect.any(AbortSignal),
    });
    expect(wrapper.findComponent(ShopifyOrderItem).props('order')).toEqual({
      id: 1048,
    });
    expect(wrapper.findComponent(ComboBox).exists()).toBe(false);
  });

  it('clears candidates when navigating to a contact without identity', async () => {
    getOrders.mockRejectedValueOnce({
      response: {
        data: {
          customers: [
            { id: 'gid://shopify/Customer/1', displayName: 'Lucía Andrade' },
          ],
        },
      },
    });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1 },
    });
    await flushPromises();
    expect(wrapper.findComponent(ComboBox).exists()).toBe(true);

    getContact.mockReturnValue({ email: null, phone_number: null });
    await wrapper.setProps({ contactId: 2 });
    await flushPromises();
    expect(wrapper.findComponent(ComboBox).exists()).toBe(false);
    expect(wrapper.findComponent(ShopifyOrderItem).exists()).toBe(false);
    expect(wrapper.text()).toContain('Añade un correo electrónico');
    expect(getOrders).toHaveBeenCalledTimes(1);
  });
});
