import { clearConnectionStatus, connectionStatus } from '../connectionStatus';

const claims = {
  aud: 'local-client',
  dest: 'https://demo.myshopify.com',
  sub: '123',
  sid: 'session-1',
};
const token = `header.${btoa(JSON.stringify(claims))}.signature`;
const status = {
  authorized: true,
  connected: true,
  shop: 'demo.myshopify.com',
  account: { id: 7, name: 'Demo store' },
};

beforeEach(() => {
  sessionStorage.clear();
  window.shopify = { idToken: vi.fn().mockResolvedValue(token) };
});

afterEach(() => {
  vi.restoreAllMocks();
});

it('reuses presentation state for the same session without storing an ID token', async () => {
  const fetchStatus = vi.fn().mockResolvedValue(status);
  expect(await connectionStatus(fetchStatus, true)).toEqual(status);
  expect(await connectionStatus(fetchStatus, true)).toEqual(status);
  expect(fetchStatus).toHaveBeenCalledExactlyOnceWith(token);
  expect(window.shopify.idToken).toHaveBeenCalledTimes(2);
  expect(sessionStorage.getItem('shopify:connection-status:v1')).not.toContain(
    token
  );
});

it.each([
  ['dest', 'https://other.myshopify.com'],
  ['sub', '456'],
  ['sid', 'session-2'],
  ['aud', 'other-client'],
])(
  'does not reuse cached account information when %s changes',
  async (claim, value) => {
    const fetchStatus = vi
      .fn()
      .mockResolvedValueOnce(status)
      .mockResolvedValueOnce({ authorized: false });
    await connectionStatus(fetchStatus, true);
    const otherToken = `header.${btoa(JSON.stringify({ ...claims, [claim]: value }))}.signature`;
    window.shopify.idToken.mockResolvedValue(otherToken);
    expect(await connectionStatus(fetchStatus, true)).toEqual({
      authorized: false,
    });
    expect(fetchStatus).toHaveBeenLastCalledWith(otherToken);
    expect(fetchStatus).toHaveBeenCalledTimes(2);
  }
);

it('checks the server on return and after invalidating a connection', async () => {
  const fetchStatus = vi.fn().mockResolvedValue(status);
  await connectionStatus(fetchStatus, true);
  await connectionStatus(fetchStatus, false);
  clearConnectionStatus();
  await connectionStatus(fetchStatus, true);
  expect(fetchStatus).toHaveBeenCalledTimes(3);
});

it('does not let an iframe storage restriction prevent authenticated requests', async () => {
  vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
    throw new DOMException('Storage blocked', 'SecurityError');
  });
  vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
    throw new DOMException('Storage blocked', 'SecurityError');
  });
  const fetchStatus = vi.fn().mockResolvedValue(status);
  expect(await connectionStatus(fetchStatus, true)).toEqual(status);
  expect(fetchStatus).toHaveBeenCalledWith(token);
});

it('[punto 5] a saved "not connected" state is never reused: the page shows "Connected" by itself after connecting', async () => {
  const notConnected = {
    authorized: false,
    connected: false,
    shop: 'demo.myshopify.com',
  };
  const fetchStatus = vi
    .fn()
    .mockResolvedValueOnce(notConnected)
    .mockResolvedValueOnce(status);
  expect(await connectionStatus(fetchStatus, true)).toEqual(notConnected);
  // the person connects in ChatHub and Shopify opens the app again
  expect(await connectionStatus(fetchStatus, true)).toEqual(status);
  expect(fetchStatus).toHaveBeenCalledTimes(2);
});
