import routes from '../agentBot.routes';
const mocks = vi.hoisted(() => ({ store: { getters: {}, dispatch: vi.fn() } }));
vi.mock('dashboard/store', () => ({ default: mocks.store }));
vi.mock('../Index.vue', () => ({ default: { template: '<div/>' } }));
vi.mock('../../SettingsWrapper.vue', () => ({
  default: { template: '<div/>' },
}));
let account;
const guard = routes.routes[0].children[0].beforeEnter;
beforeEach(() => {
  account = { id: 1 };
  mocks.store.dispatch.mockReset();
  mocks.store.getters = {
    'accounts/getAccount': () => account,
    'accounts/isFeatureEnabledonAccount': (id, flag) =>
      account.features?.[flag] === true,
  };
});

it('MENU-07 waits for account features before resolving a fresh connector URL', async () => {
  let finish;
  mocks.store.dispatch.mockImplementation(
    () =>
      new Promise(resolve => {
        finish = resolve;
      })
  );
  const next = vi.fn();
  const pending = guard({ params: { accountId: '1' } }, {}, next);
  expect(next).not.toHaveBeenCalled();
  expect(mocks.store.dispatch).toHaveBeenCalledWith('accounts/get', {
    accountId: '1',
  });
  account.features = { agent_bots: true };
  finish(account);
  await pending;
  expect(next).toHaveBeenCalledWith();
});

it('keeps a loaded disabled connector account refused without refetching', async () => {
  account.features = {};
  const next = vi.fn();
  await guard({ params: { accountId: '1' } }, {}, next);
  expect(next).toHaveBeenCalledWith('/app/accounts/1/dashboard');
  expect(mocks.store.dispatch).not.toHaveBeenCalled();
});
