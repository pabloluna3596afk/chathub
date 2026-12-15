import {
  rememberShopifyCatalog,
  takeShopifyCatalogReturn,
} from '../shopifyCatalogReturn';

describe('Shopify OAuth return to Captain', () => {
  beforeEach(() => sessionStorage.clear());

  it('returns to the originating assistant once', () => {
    rememberShopifyCatalog('1', 3);
    expect(takeShopifyCatalogReturn('1')).toEqual({
      name: 'captain_assistants_settings_shopify_catalog_index',
      params: { accountId: '1', assistantId: '3' },
    });
    expect(takeShopifyCatalogReturn('1')).toBeNull();
  });

  it('isolates the return target by account', () => {
    rememberShopifyCatalog('1', 3);
    expect(takeShopifyCatalogReturn('2')).toBeNull();
    expect(takeShopifyCatalogReturn('1').params.assistantId).toBe('3');
  });

  it('does not navigate to arbitrary stored destinations', () => {
    sessionStorage.setItem(
      'captain-shopify-return:1',
      'https://outside.example'
    );
    expect(takeShopifyCatalogReturn('1')).toBeNull();
  });
});
