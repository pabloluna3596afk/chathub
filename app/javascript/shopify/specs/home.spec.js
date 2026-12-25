import { notificationConfig, startShopifyHome, templateBody } from '../home';

const template = {
  name: 'order_confirmed',
  language: 'es',
  components: [{ type: 'BODY', text: 'Pedido {{1}} confirmado.' }],
};
const tokenPayload = {
  aud: 'local-client',
  dest: 'https://demo.myshopify.com',
  sub: '123',
  sid: 'demo-session',
};
const token = `header.${btoa(JSON.stringify(tokenPayload))}.signature`;
const copy = {
  home: {
    checking: 'Checking',
    session_error: 'Session expired',
    admin_required: 'Admin required',
    ready: '%{shop}',
    linked_account: '%{name}',
  },
  embedded: {
    connected: 'Connected',
    connection: 'Connection',
    no_account: 'No account',
    not_connected: 'Disconnected',
    paused: 'Paused',
    unavailable: 'Unavailable',
  },
  frontend_url: 'https://local.test',
  page: 'home',
  notices_enabled: true,
};
let stopHome;

beforeEach(() => {
  sessionStorage.clear();
  stopHome = undefined;
  vi.stubGlobal('open', vi.fn());
  document.body.innerHTML =
    '<s-banner id="connection-banner"></s-banner><s-badge id="connection-badge"></s-badge><s-paragraph id="connection-status"></s-paragraph><s-button id="connect-account"></s-button><s-button id="open-chathub" hidden></s-button><s-paragraph id="notice-summary"></s-paragraph><s-paragraph id="account-name"></s-paragraph><s-paragraph id="error-message"></s-paragraph><s-banner id="request-error" hidden></s-banner>';
  window.shopify = {
    idToken: vi.fn().mockResolvedValue(token),
    toast: { show: vi.fn() },
  };
  document.body.insertAdjacentHTML(
    'beforeend',
    '<s-button id="support-chathub" href="mailto:soporte@paluhub.com"></s-button>'
  );
  vi.stubGlobal('fetch', vi.fn());
});

afterEach(() => {
  stopHome?.();
  vi.unstubAllGlobals();
});

it('reads the actual template body without substituting invented customer data', () => {
  expect(templateBody(template)).toBe('Pedido {{1}} confirmado.');
  expect(templateBody(undefined)).toBe('');
});

it('authenticates each backend request and opens only the authorized account', async () => {
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: true,
      connected: true,
      shop: 'demo.myshopify.com',
      account: { id: 7, name: 'Store' },
    }),
  });
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({ config: { enabled: false } }),
  });
  stopHome = await startShopifyHome(copy);
  expect(window.shopify.idToken).toHaveBeenCalledTimes(2);
  expect(
    fetch.mock.calls.every(
      ([, options]) =>
        options.headers.Authorization === `Bearer ${token}` &&
        options.credentials === 'omit'
    )
  ).toBe(true);
  expect(document.getElementById('open-chathub').getAttribute('href')).toBe(
    'https://local.test/app/accounts/7/dashboard'
  );
  expect(document.getElementById('notice-summary').textContent).toBe('Paused');
  expect(document.getElementById('support-chathub').getAttribute('href')).toBe(
    'mailto:soporte@paluhub.com'
  );
});

it('does not request notification data when notifications are excluded from the submission', async () => {
  document.getElementById('notice-summary').remove();
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: true,
      connected: true,
      shop: 'demo.myshopify.com',
      account: { id: 7, name: 'Store' },
    }),
  });
  stopHome = await startShopifyHome({ ...copy, notices_enabled: false });

  expect(fetch).toHaveBeenCalledTimes(1);
  expect(fetch.mock.calls[0][0]).toBe('/shopify/home/status');
  expect(document.getElementById('open-chathub').getAttribute('href')).toBe(
    'https://local.test/app/accounts/7/dashboard'
  );
  expect(document.getElementById('request-error').hidden).toBe(true);
  stopHome();
  stopHome = await startShopifyHome({
    ...copy,
    page: 'help',
    notices_enabled: false,
  });
  expect(fetch).toHaveBeenCalledTimes(1);
  expect(document.getElementById('connection-badge').textContent).toBe(
    'Connected'
  );
  expect(document.getElementById('connection-banner').hidden).toBe(true);
});

it('opens ChatHub directly and refreshes the connection automatically on return', async () => {
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: false,
      connected: false,
      shop: 'demo.myshopify.com',
    }),
  });
  stopHome = await startShopifyHome(copy);
  expect(document.getElementById('connect-account').disabled).toBe(false);
  expect(document.getElementById('support-chathub').disabled).not.toBe(true);
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      link_url: 'https://local.test/app#shopify_link=nonce',
    }),
  });
  document.getElementById('connect-account').click();
  expect(
    document.getElementById('connect-account').hasAttribute('loading')
  ).toBe(true);
  await vi.waitFor(() => {
    expect(window.open).toHaveBeenCalledWith(
      'https://local.test/app#shopify_link=nonce',
      '_top'
    );
  });
  expect(window.open).toHaveBeenCalledTimes(1);
  expect(fetch.mock.calls[1][0]).toBe('/shopify/home/link');
  expect(fetch.mock.calls[1][1].method).toBe('POST');
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: true,
      connected: true,
      shop: 'demo.myshopify.com',
      account: { id: 7, name: 'Store' },
    }),
  });
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({ config: { enabled: false } }),
  });
  window.dispatchEvent(new Event('focus'));
  document.dispatchEvent(new Event('visibilitychange'));
  await vi.waitFor(() => {
    expect(document.getElementById('connection-status').textContent).toBe(
      'Connected'
    );
  });
  expect(window.shopify.idToken).toHaveBeenCalledTimes(4);
});

it('does not request account settings for an unauthorized Shopify user', async () => {
  fetch.mockResolvedValue({
    ok: true,
    json: async () => ({
      authorized: false,
      connected: true,
      shop: 'demo.myshopify.com',
    }),
  });
  stopHome = await startShopifyHome(copy);
  expect(fetch).toHaveBeenCalledTimes(1);
  expect(document.getElementById('open-chathub').hidden).toBe(true);
  expect(document.getElementById('connection-status').textContent).toBe(
    'Admin required'
  );
});

it('shows an actionable session error when authentication fails', async () => {
  fetch.mockResolvedValue({ ok: false, json: async () => ({}) });
  stopHome = await startShopifyHome(copy);
  expect(document.getElementById('error-message').textContent).toBe(
    'Session expired'
  );
  expect(document.getElementById('request-error').hidden).toBe(false);
});

it('ignores a second click while the connection link is being requested', async () => {
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: false,
      connected: false,
      shop: 'demo.myshopify.com',
    }),
  });
  stopHome = await startShopifyHome(copy);
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      link_url: 'https://local.test/app#shopify_link=nonce',
    }),
  });
  const button = document.getElementById('connect-account');
  button.click();
  button.click();
  await vi.waitFor(() => expect(window.open).toHaveBeenCalledTimes(1));
  expect(fetch).toHaveBeenCalledTimes(2);
});

it('sends the Shopify page language so the sign-in screen can speak it', async () => {
  document.documentElement.lang = 'es';
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: false,
      connected: false,
      shop: 'demo.myshopify.com',
    }),
  });
  stopHome = await startShopifyHome(copy);
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({ link_url: 'https://local.test/app' }),
  });
  document.getElementById('connect-account').click();
  await vi.waitFor(() => expect(fetch).toHaveBeenCalledTimes(2));
  expect(JSON.parse(fetch.mock.calls[1][1].body)).toEqual({ locale: 'es' });
  document.documentElement.lang = '';
});

it('never opens a window when the exchange fails and allows another attempt', async () => {
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: false,
      connected: false,
      shop: 'demo.myshopify.com',
    }),
  });
  stopHome = await startShopifyHome(copy);
  fetch.mockResolvedValueOnce({
    ok: false,
    json: async () => ({ error: 'Exchange failed' }),
  });
  document.getElementById('connect-account').click();
  await vi.waitFor(() =>
    expect(document.getElementById('connect-account').disabled).toBe(false)
  );
  expect(window.open).not.toHaveBeenCalled();
  expect(
    document.getElementById('connect-account').hasAttribute('loading')
  ).toBe(false);
  expect(document.getElementById('error-message').textContent).toBe(
    'Exchange failed'
  );
});

it('saves only enabled notification types and their selected variable mapping', () => {
  document.body.innerHTML =
    '<s-checkbox id="notices-enabled"></s-checkbox><s-select id="notice-inbox"></s-select><s-checkbox id="enabled-order_created"></s-checkbox><s-select id="template-order_created"></s-select><s-stack id="mapping-order_created"><s-select data-variable="1"></s-select></s-stack><s-checkbox id="enabled-fulfillment_updated"></s-checkbox>';
  document.getElementById('notices-enabled').checked = true;
  document.getElementById('notice-inbox').value = '5';
  document.getElementById('enabled-order_created').checked = true;
  document.getElementById('template-order_created').value = '0';
  document.querySelector('[data-variable]').value = 'order_number';
  const settings = {
    inboxes: [{ id: 5, templates: [template] }],
    labels: { order_created: 'Order', fulfillment_updated: 'Shipping' },
  };
  expect(notificationConfig(settings)).toEqual({
    enabled: true,
    inbox_id: 5,
    events: {
      order_created: {
        name: 'order_confirmed',
        language: 'es',
        body: { 1: 'order_number' },
      },
    },
  });
  document.getElementById('notice-inbox').value = '';
  expect(notificationConfig(settings)).toEqual({ enabled: false });
});

it('reuses the connection between sections without a checking banner', async () => {
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: true,
      connected: true,
      shop: 'demo.myshopify.com',
      account: { id: 7, name: 'Store' },
    }),
  });
  stopHome = await startShopifyHome({ ...copy, page: 'privacy' });
  expect(fetch).toHaveBeenCalledTimes(1);
  stopHome();
  stopHome = await startShopifyHome({ ...copy, page: 'help' });
  expect(fetch).toHaveBeenCalledTimes(1);
  expect(document.getElementById('connection-badge').textContent).toBe(
    'Connected'
  );
  expect(document.getElementById('connection-banner').hidden).toBe(true);
  expect(document.getElementById('connect-account').hidden).toBe(true);
  expect(document.getElementById('open-chathub').hidden).toBe(false);
  window.dispatchEvent(new Event('focus'));
  document.dispatchEvent(new Event('visibilitychange'));
  await vi.waitFor(() => expect(fetch).toHaveBeenCalledTimes(1));
});

it('revalidates a connected session on focus and removes stale account information on rejection', async () => {
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: true,
      connected: true,
      shop: 'demo.myshopify.com',
      account: { id: 7, name: 'Store' },
    }),
  });
  stopHome = await startShopifyHome({ ...copy, page: 'privacy' });
  fetch.mockResolvedValueOnce({ ok: false, json: async () => ({}) });
  window.dispatchEvent(new Event('blur'));
  window.dispatchEvent(new Event('focus'));
  document.dispatchEvent(new Event('visibilitychange'));
  await vi.waitFor(() =>
    expect(document.getElementById('request-error').hidden).toBe(false)
  );
  expect(fetch).toHaveBeenCalledTimes(2);
  expect(window.shopify.idToken).toHaveBeenCalledTimes(2);
  expect(document.getElementById('open-chathub').hidden).toBe(true);
  expect(document.getElementById('account-name').textContent).toBe('');
  expect(sessionStorage.getItem('shopify:connection-status:v1')).toBeNull();
});

it('invalidates cached state after disconnecting with a fresh authenticated request', async () => {
  document.body.insertAdjacentHTML(
    'beforeend',
    '<s-button id="confirm-disconnect"></s-button><s-modal id="disconnect-modal"></s-modal>'
  );
  document.getElementById('disconnect-modal').hideOverlay = vi.fn();
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: true,
      connected: true,
      shop: 'demo.myshopify.com',
      account: { id: 7, name: 'Store' },
    }),
  });
  stopHome = await startShopifyHome({ ...copy, page: 'privacy' });
  fetch.mockResolvedValueOnce({ ok: true, status: 204 });
  fetch.mockResolvedValueOnce({
    ok: true,
    json: async () => ({
      authorized: false,
      connected: false,
      shop: 'demo.myshopify.com',
    }),
  });
  document.getElementById('confirm-disconnect').click();
  await vi.waitFor(() =>
    expect(document.getElementById('connection-badge').textContent).toBe(
      'Disconnected'
    )
  );
  expect(fetch.mock.calls[1][0]).toBe('/shopify/home/disconnect');
  expect(fetch.mock.calls[1][1]).toMatchObject({
    method: 'DELETE',
    headers: { Authorization: `Bearer ${token}` },
    body: '{"confirmed":true}',
  });
  expect(window.shopify.idToken).toHaveBeenCalledTimes(3);
  expect(document.getElementById('connect-account').hidden).toBe(false);
});
