/* global axios */
import { mount, flushPromises } from '@vue/test-utils';
import { ref, nextTick } from 'vue';
import ShopifyInstallation from '../ShopifyInstallation.vue';
import {
  captureShopifyInstallation,
  clearShopifyInstallation,
} from 'dashboard/composables/useShopifyInstallation';

const user = ref({});
const replace = vi.fn();
const first = { id: 1, name: 'First', role: 'administrator', status: 'active' };
const second = {
  id: 4,
  name: 'Second',
  role: 'administrator',
  status: 'active',
};
const wrappers = [];

vi.mock('dashboard/composables/store', () => ({ useMapGetter: () => user }));
vi.mock('vue-router', () => ({ useRouter: () => ({ replace }) }));
const i18nLocale = ref('en');
const uiSettings = ref({});
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings }),
}));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    locale: i18nLocale,
    t: (key, params) =>
      params ? `${key}|${Object.values(params).join('|')}` : key,
  }),
}));

const mountInstallation = () => {
  const wrapper = mount(ShopifyInstallation, {
    global: {
      stubs: {
        Button: {
          props: ['label', 'disabled', 'isLoading'],
          template:
            '<button :disabled="disabled" :data-loading="isLoading">{{ label }}</button>',
        },
        StepProgress: {
          props: ['steps', 'current'],
          template:
            '<ol data-testid="steps" :data-current="current"><li v-for="step in steps" :key="step">{{ step }}</li></ol>',
        },
        ComboBox: {
          name: 'ComboBox',
          props: ['options', 'modelValue'],
          template:
            '<select><option v-for="option in options" :key="option.value" :value="option.value">{{ option.label }}</option></select>',
        },
      },
    },
  });
  wrappers.push(wrapper);
  return wrapper;
};

beforeEach(() => {
  user.value = { id: 7, accounts: [first] };
  uiSettings.value = {};
  i18nLocale.value = 'en';
  window.history.replaceState({}, '', `/app#shopify_link=${'a'.repeat(64)}`);
  captureShopifyInstallation();
  vi.stubGlobal('axios', { get: vi.fn(), post: vi.fn() });
  axios.get.mockResolvedValue({ data: { csrf_token: 'csrf' } });
  axios.post.mockResolvedValue({
    data: { shop: 'store.myshopify.com', account: first },
  });
});

afterEach(() => {
  wrappers.splice(0).forEach(wrapper => wrapper.unmount());
  clearShopifyInstallation();
  vi.unstubAllGlobals();
});

const connectButton = wrapper => wrapper.get('section button');
const label = (wrapper, text) =>
  wrapper.findAll('button').find(button => button.text().includes(text));

it('[fila 1] con sesión y una cuenta: muestra los tres pasos, tienda y cuenta, y conecta', async () => {
  const wrapper = mountInstallation();
  await flushPromises();
  expect(
    wrapper.findAll('[data-testid="steps"] li').map(li => li.text())
  ).toEqual([
    'INTEGRATION_SETTINGS.SHOPIFY.LINK.STEPS.ACCOUNT',
    'INTEGRATION_SETTINGS.SHOPIFY.LINK.STEPS.REVIEW',
    'INTEGRATION_SETTINGS.SHOPIFY.LINK.STEPS.CONNECT',
  ]);
  expect(wrapper.get('[data-testid="steps"]').attributes('data-current')).toBe(
    '2'
  );
  expect(wrapper.get('[data-testid="pair-shop"]').text()).toBe('store');
  expect(wrapper.get('[data-testid="pair-domain"]').text()).toBe(
    'store.myshopify.com'
  );
  // one sentence under the steps, and cancel sits beside the connect button
  expect(wrapper.text()).toContain('.REVIEW_HELP');
  expect(wrapper.text()).not.toContain('.LINK.HELP');
  const row = wrapper.get('section .flex-wrap');
  expect(row.findAll('button').map(b => b.text())).toEqual([
    'INTEGRATION_SETTINGS.SHOPIFY.LINK.CONFIRM',
    'INTEGRATION_SETTINGS.SHOPIFY.LINK.CANCEL',
  ]);
  expect(wrapper.get('[data-testid="pair-account"]').text()).toBe('First');
  expect(wrapper.find('select').exists()).toBe(false);
  axios.post.mockResolvedValueOnce({ data: { connected: true } });
  await connectButton(wrapper).trigger('click');
  await flushPromises();
  expect(axios.post).toHaveBeenLastCalledWith(
    '/api/v1/accounts/1/integrations/shopify/link',
    { nonce: 'a'.repeat(64) },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
  expect(wrapper.get('[data-testid="steps"]').attributes('data-current')).toBe(
    '4'
  );
  expect(wrapper.get('h1').text()).toBe(
    'INTEGRATION_SETTINGS.SHOPIFY.LINK.SUCCESS|First'
  );
});

it('[R9] mientras conecta muestra carga real y el texto «Conectando», sin avances inventados', async () => {
  const wrapper = mountInstallation();
  await flushPromises();
  let finish;
  axios.post.mockImplementationOnce(
    () =>
      new Promise(resolve => {
        finish = resolve;
      })
  );
  await connectButton(wrapper).trigger('click');
  await nextTick();
  expect(connectButton(wrapper).text()).toBe(
    'INTEGRATION_SETTINGS.SHOPIFY.LINK.CONNECTING'
  );
  expect(connectButton(wrapper).attributes('data-loading')).toBe('true');
  expect(label(wrapper, '.CANCEL')).toBeUndefined();
  expect(wrapper.text()).not.toContain('.REVIEW_HELP');
  expect(wrapper.get('[data-testid="steps"]').attributes('data-current')).toBe(
    '3'
  );
  finish({ data: { connected: true } });
  await flushPromises();
  expect(wrapper.get('[data-testid="steps"]').attributes('data-current')).toBe(
    '4'
  );
});

it('[fila 11] doble clic: un solo envío de la conexión', async () => {
  const wrapper = mountInstallation();
  await flushPromises();
  let finish;
  axios.post.mockImplementationOnce(
    () =>
      new Promise(resolve => {
        finish = resolve;
      })
  );
  const button = connectButton(wrapper);
  await button.trigger('click');
  await button.trigger('click');
  finish({ data: { connected: true } });
  await flushPromises();
  expect(
    axios.post.mock.calls.filter(call => call[0].endsWith('/link'))
  ).toHaveLength(1);
});

it('[fila 5] varias cuentas: pide elegir y conecta la elegida', async () => {
  user.value.accounts = [
    first,
    second,
    { ...first, id: 5, role: 'agent' },
    { ...first, id: 6, status: 'suspended' },
  ];
  const wrapper = mountInstallation();
  await flushPromises();
  expect(axios.post).not.toHaveBeenCalled();
  expect(wrapper.get('[data-testid="steps"]').attributes('data-current')).toBe(
    '1'
  );
  expect(wrapper.findAll('option').map(option => option.text())).toEqual([
    'First',
    'Second',
  ]);
  axios.post.mockResolvedValueOnce({
    data: { shop: 'store.myshopify.com', account: second },
  });
  wrapper.findComponent({ name: 'ComboBox' }).vm.$emit('update:modelValue', 4);
  await flushPromises();
  expect(wrapper.get('[data-testid="pair-account"]').text()).toBe('Second');
  expect(axios.post).toHaveBeenCalledWith(
    '/api/v1/accounts/4/integrations/shopify/link_preview',
    { nonce: 'a'.repeat(64) },
    { headers: { 'X-CSRF-Token': 'csrf' }, signal: expect.any(AbortSignal) }
  );
  axios.post.mockResolvedValueOnce({ data: { connected: true } });
  await connectButton(wrapper).trigger('click');
  await flushPromises();
  expect(axios.post).toHaveBeenLastCalledWith(
    '/api/v1/accounts/4/integrations/shopify/link',
    { nonce: 'a'.repeat(64) },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
});

it('[fila 5] cambiar de cuenta cancela la revisión anterior', async () => {
  user.value.accounts = [first, second];
  let resolveFirst;
  axios.post.mockImplementationOnce(
    () =>
      new Promise(resolve => {
        resolveFirst = resolve;
      })
  );
  const wrapper = mountInstallation();
  wrapper.findComponent({ name: 'ComboBox' }).vm.$emit('update:modelValue', 1);
  await flushPromises();
  const firstSignal = axios.post.mock.calls[0][2].signal;
  axios.post.mockResolvedValueOnce({
    data: { shop: 'store.myshopify.com', account: second },
  });
  wrapper.findComponent({ name: 'ComboBox' }).vm.$emit('update:modelValue', 4);
  await flushPromises();
  resolveFirst({ data: { shop: 'store.myshopify.com', account: first } });
  await flushPromises();
  expect(firstSignal.aborted).toBe(true);
  expect(wrapper.get('[data-testid="pair-account"]').text()).toBe('Second');
});

it('[fila 6] quien no es administrador: mensaje claro y nada que confirmar', async () => {
  user.value.accounts = [{ ...first, role: 'agent' }];
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.text()).toContain('.NO_ACCOUNTS');
  expect(wrapper.find('section').exists()).toBe(false);
  expect(axios.post).not.toHaveBeenCalled();
});

it('[fila 6] si el servidor rechaza por no ser administrador, dice la razón exacta sin reintentar', async () => {
  axios.post.mockRejectedValueOnce({
    response: { data: { code: 'admin_required' } },
  });
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain(
    '.ERRORS.ADMIN_REQUIRED'
  );
  expect(label(wrapper, '.RETRY')).toBeUndefined();
});

it('no confirma una revisión que no coincide con la cuenta', async () => {
  axios.post.mockResolvedValueOnce({
    data: { shop: 'store.myshopify.com', account: second },
  });
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain('.ERROR');
  expect(wrapper.find('section').exists()).toBe(false);
});

it('quita la confirmación si cambia el administrador con sesión', async () => {
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.find('section').exists()).toBe(true);
  user.value = { id: 8, accounts: [] };
  await flushPromises();
  expect(wrapper.find('section').exists()).toBe(false);
});

it('[fila 8] otra tienda activa: avisa y pide reemplazar', async () => {
  axios.post.mockResolvedValueOnce({
    data: {
      shop: 'new.myshopify.com',
      account: first,
      replaces: 'old.myshopify.com',
    },
  });
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('section').text()).toContain(
    '.REPLACE|old.myshopify.com|new.myshopify.com'
  );
  expect(connectButton(wrapper).text()).toContain('.CONFIRM_REPLACE');
  axios.post.mockResolvedValueOnce({ data: { shop: 'new.myshopify.com' } });
  await connectButton(wrapper).trigger('click');
  await flushPromises();
  expect(axios.post).toHaveBeenLastCalledWith(
    '/api/v1/accounts/1/integrations/shopify/link',
    { nonce: 'a'.repeat(64), replace: true },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
});

it('[fila 9] tienda activa en otra cuenta: mensaje claro, sin botón de reintentar', async () => {
  axios.post.mockRejectedValueOnce({
    response: { data: { code: 'shop_in_use' } },
  });
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain('.ERRORS.SHOP_IN_USE');
  expect(label(wrapper, '.RETRY')).toBeUndefined();
});

it('[fila 10] permiso caducado o ya usado: pide abrir ChatHub desde Shopify, sin reintentar', async () => {
  axios.post.mockRejectedValueOnce({ response: { data: { code: 'expired' } } });
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain('.ERRORS.EXPIRED');
  expect(label(wrapper, '.RETRY')).toBeUndefined();
});

it('[fila 10] sin permiso guardado: explica que hay que abrir ChatHub desde Shopify', async () => {
  clearShopifyInstallation();
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.text()).toContain('.LINK.EXPIRED');
  expect(wrapper.find('section').exists()).toBe(false);
});

it('[R7] un fallo desconocido dice qué pasó y deja reintentar', async () => {
  axios.post.mockRejectedValueOnce(new Error('network'));
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain('.LINK.ERROR');
  expect(label(wrapper, '.RETRY')).toBeDefined();
});

it('[fila 14] al terminar vuelve a la app de esa tienda con la dirección que armó el servidor', async () => {
  const assign = vi.fn();
  vi.stubGlobal('location', { ...window.location, assign });
  const wrapper = mountInstallation();
  await flushPromises();
  axios.post.mockResolvedValueOnce({
    data: {
      shop: 'store.myshopify.com',
      return_url: 'https://store.myshopify.com/admin/apps/client-1',
    },
  });
  await connectButton(wrapper).trigger('click');
  await flushPromises();
  await label(wrapper, '.BACK_TO_SHOPIFY').trigger('click');
  expect(assign).toHaveBeenCalledWith(
    'https://store.myshopify.com/admin/apps/client-1'
  );
});

it('[fila 14] sin dirección del servidor no inventa ninguna: no hay botón de volver', async () => {
  const wrapper = mountInstallation();
  await flushPromises();
  axios.post.mockResolvedValueOnce({ data: { shop: 'store.myshopify.com' } });
  await connectButton(wrapper).trigger('click');
  await flushPromises();
  expect(label(wrapper, '.BACK_TO_SHOPIFY')).toBeUndefined();
  expect(wrapper.text()).toContain('.RETURN_TO_SHOPIFY');
});

it('[R8] cancelar no cambia nada y ofrece volver a Shopify', async () => {
  const wrapper = mountInstallation();
  axios.post.mockResolvedValueOnce({
    data: {
      shop: 'store.myshopify.com',
      account: first,
      return_url: 'https://store.myshopify.com/admin/apps/client-1',
    },
  });
  await flushPromises();
  await label(wrapper, '.CANCEL').trigger('click');
  expect(wrapper.text()).toContain('.CANCELLED');
  expect(label(wrapper, '.BACK_TO_SHOPIFY')).toBeDefined();
  expect(axios.post.mock.calls.some(call => call[0].endsWith('/link'))).toBe(
    false
  );
});

describe('[fila 13 / R10] idioma', () => {
  it('usa el idioma de la persona si lo eligió', async () => {
    uiSettings.value = { locale: 'es' };
    user.value.accounts = [{ ...first, locale: 'pt_BR' }];
    mountInstallation();
    await flushPromises();
    expect(i18nLocale.value).toBe('es');
  });

  it('si no eligió, usa el idioma de la cuenta', async () => {
    user.value.accounts = [{ ...first, locale: 'es' }];
    mountInstallation();
    await flushPromises();
    expect(i18nLocale.value).toBe('es');
  });

  it('si la cuenta no lo tiene, conserva el de Shopify', async () => {
    window.history.replaceState(
      {},
      '',
      `/app#shopify_link=${'a'.repeat(64)}&shopify_locale=pt_BR`
    );
    captureShopifyInstallation();
    mountInstallation();
    await flushPromises();
    expect(i18nLocale.value).toBe('pt_BR');
  });

  it('al salir de esta pantalla devuelve el idioma que tenía el panel', async () => {
    i18nLocale.value = 'en';
    user.value.accounts = [{ ...first, locale: 'es' }];
    const wrapper = mountInstallation();
    await flushPromises();
    expect(i18nLocale.value).toBe('es');
    wrapper.unmount();
    expect(i18nLocale.value).toBe('en');
  });
});
