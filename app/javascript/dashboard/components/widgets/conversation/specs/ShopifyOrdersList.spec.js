import { flushPromises, shallowMount } from '@vue/test-utils';
import { computed } from 'vue';
import { createStore } from 'vuex';
import { withFullI18n } from 'test-i18n';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ShopifyOrdersList from '../ShopifyOrdersList.vue';
import ShopifyOrderItem from '../ShopifyOrderItem.vue';
import shopifyOrders, {
  CACHE_TTL,
} from 'dashboard/store/modules/shopifyOrders';

const { getOrders, getContact, testStore } = vi.hoisted(() => ({
  getOrders: vi.fn(),
  getContact: vi.fn(),
  testStore: { current: null },
}));

vi.mock('dashboard/api/integrations/shopify', () => ({
  default: { getOrders },
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => computed(() => testStore.current.getters[key]),
  useStore: () => testStore.current,
}));

const i18n = withFullI18n('es');

describe('ShopifyOrdersList', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'es';
    getContact.mockReturnValue({ email: 'compras@example.com' });
    testStore.current = createStore({
      getters: {
        getCurrentAccountId: () => 1,
        getCurrentUserID: () => 1,
        'accounts/isFeatureEnabledonAccount': () => () => true,
        'contacts/getContact': () => getContact,
        'integrations/getIntegration': () => () => ({
          hooks: [{ id: 1, reference_id: 'demo.myshopify.com' }],
        }),
      },
      modules: { shopifyOrders },
    });
  });

  it('shows the last orders immediately after remounting and refreshes without a spinner', async () => {
    getOrders.mockResolvedValueOnce({ data: { orders: [{ id: 10 }] } });
    const first = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    await flushPromises();
    first.unmount();
    let resolve;
    getOrders.mockImplementationOnce(
      () =>
        new Promise(done => {
          resolve = done;
        })
    );
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    expect(wrapper.findComponent(ShopifyOrderItem).props('order')).toEqual({
      id: 10,
    });
    expect(wrapper.findComponent({ name: 'Spinner' }).exists()).toBe(false);
    resolve({ data: { orders: [{ id: 11 }] } });
    await flushPromises();
    expect(wrapper.findComponent(ShopifyOrderItem).props('order')).toEqual({
      id: 11,
    });
    wrapper.unmount();
  });

  it('keeps cached orders with a discreet notice when background refresh fails', async () => {
    i18n.global.locale.value = 'en';
    getOrders.mockResolvedValueOnce({ data: { orders: [{ id: 10 }] } });
    const first = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    await flushPromises();
    first.unmount();
    getOrders.mockRejectedValueOnce({ response: { status: 503 } });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    await flushPromises();
    expect(wrapper.findComponent(ShopifyOrderItem).exists()).toBe(true);
    expect(wrapper.get('[role="status"]').text()).toContain(
      'Could not update orders'
    );
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
    wrapper.unmount();
  });

  it('revalidates expired orders instead of presenting a successful search as empty', async () => {
    getOrders.mockResolvedValueOnce({ data: { orders: [{ id: 10 }] } });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    await flushPromises();
    const [key, entry] = Object.entries(
      testStore.current.state.shopifyOrders.records
    )[0];
    getOrders.mockResolvedValueOnce({ data: { orders: [{ id: 11 }] } });

    testStore.current.commit('shopifyOrders/set', {
      key,
      entry: { ...entry, fetchedAt: Date.now() - CACHE_TTL },
    });
    await flushPromises();

    expect(getOrders).toHaveBeenCalledTimes(2);
    expect(wrapper.findComponent(ShopifyOrderItem).props('order')).toEqual({
      id: 11,
    });
    expect(wrapper.text()).not.toContain('No se encontraron pedidos');
    wrapper.unmount();
  });

  it('removes cached orders when refresh loses authorization', async () => {
    getOrders.mockResolvedValueOnce({ data: { orders: [{ id: 10 }] } });
    const first = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    await flushPromises();
    first.unmount();
    getOrders.mockRejectedValueOnce({ response: { status: 403 } });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    await flushPromises();
    expect(wrapper.findComponent(ShopifyOrderItem).exists()).toBe(false);
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    expect(getOrders).toHaveBeenCalledTimes(2);
    wrapper.unmount();
  });

  it('explains the missing contact details without requesting orders', async () => {
    getContact.mockReturnValue({ email: null, phone_number: null });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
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
      props: { contactId: 1, conversationId: 1 },
    });
    await flushPromises();

    expect(wrapper.text()).toContain('No se encontraron pedidos');
    expect(wrapper.text()).not.toContain('Añade un correo');
  });

  it.each(['drafts only', 'orders older than 60 days'])(
    'explains an empty visible window for a matched customer with %s',
    async () => {
      getOrders.mockResolvedValue({
        data: { orders: [], customer_id: 'gid://shopify/Customer/1' },
      });
      const wrapper = shallowMount(ShopifyOrdersList, {
        props: { contactId: 1, conversationId: 1 },
      });
      await flushPromises();

      expect(wrapper.get('[role="status"]').text()).toBe(
        'No hay pedidos visibles en los últimos 60 días. Los borradores no aparecen.'
      );
      expect(wrapper.findComponent(ComboBox).exists()).toBe(false);
      i18n.global.locale.value = 'en';
      await flushPromises();
      expect(wrapper.text()).toContain(
        'No orders are visible in the last 60 days. Draft orders are not shown.'
      );
    }
  );

  it('shows loading and a readable error instead of an empty panel', async () => {
    let rejectRequest;
    getOrders.mockImplementationOnce(
      () =>
        new Promise((_, reject) => {
          rejectRequest = reject;
        })
    );
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    expect(wrapper.get('[role="status"]').text()).toContain(
      'Cargando pedidos de Shopify'
    );
    rejectRequest(new Error('Unavailable'));
    await flushPromises();

    expect(wrapper.get('[role="alert"]').text()).toContain(
      'Error al cargar los pedidos'
    );
    expect(wrapper.text()).not.toContain('Los borradores no aparecen');
  });

  it('retries the chosen customer after a failed selection request', async () => {
    const customerId = 'gid://shopify/Customer/1';
    getOrders.mockRejectedValueOnce({
      response: {
        data: { customers: [{ id: customerId, displayName: 'Cliente demo' }] },
      },
    });
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
      global: { stubs: { Button: false } },
    });
    await flushPromises();
    wrapper.findComponent(ComboBox).vm.$emit('update:modelValue', customerId);
    await flushPromises();
    getOrders.mockRejectedValueOnce(new Error('Unavailable'));
    await wrapper.findComponent(Button).trigger('click');
    await flushPromises();
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    getOrders.mockResolvedValueOnce({
      data: { orders: [], customer_id: customerId },
    });
    await wrapper.findComponent(Button).trigger('click');
    await flushPromises();

    expect(getOrders).toHaveBeenLastCalledWith(1, {
      customerId,
      conversationId: 1,
      signal: expect.any(AbortSignal),
    });
    expect(wrapper.text()).toContain('Los borradores no aparecen');
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
  });

  it('does not overwrite a new contact with a late response for the previous contact', async () => {
    let resolveFirst;
    getOrders.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveFirst = resolve;
        })
    );
    const wrapper = shallowMount(ShopifyOrdersList, {
      props: { contactId: 1, conversationId: 1 },
    });
    const firstSignal = getOrders.mock.calls[0][1].signal;
    getContact.mockReturnValue({ email: 'another@example.com' });
    getOrders.mockResolvedValueOnce({
      data: { orders: [], customer_id: 'gid://shopify/Customer/2' },
    });
    await wrapper.setProps({ contactId: 2 });
    await flushPromises();
    resolveFirst({
      data: { orders: [{ id: 1048 }], customer_id: 'gid://shopify/Customer/1' },
    });
    await flushPromises();

    expect(firstSignal.aborted).toBe(true);
    expect(wrapper.findComponent(ShopifyOrderItem).exists()).toBe(false);
    expect(wrapper.text()).toContain('Los borradores no aparecen');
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
      props: { contactId: 1, conversationId: 1 },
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
      conversationId: 1,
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
      props: { contactId: 1, conversationId: 1 },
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
