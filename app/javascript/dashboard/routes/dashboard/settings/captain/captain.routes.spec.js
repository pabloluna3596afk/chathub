import captain from './captain.routes';

describe('hidden Settings > Captain route', () => {
  const [route] = captain.routes;
  const [index] = route.children;

  it('keeps its name and address so old links open', () => {
    expect(route.path).toContain('accounts/:accountId/settings/captain');
    expect(index.name).toBe('captain_settings_index');
    expect(index.meta.permissions).toEqual(['administrator']);
  });

  it('sends the administrator to Support tasks, on the same account', () => {
    expect(index.redirect({ params: { accountId: '7' } })).toEqual({
      name: 'ai_settings_index',
      params: { accountId: '7' },
    });
  });
});
