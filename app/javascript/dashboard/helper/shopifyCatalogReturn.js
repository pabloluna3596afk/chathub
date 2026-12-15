const returnKey = accountId => `captain-shopify-return:${accountId}`;

export const rememberShopifyCatalog = (accountId, assistantId) => {
  sessionStorage.setItem(returnKey(accountId), String(assistantId));
};

export const takeShopifyCatalogReturn = accountId => {
  const key = returnKey(accountId);
  const assistantId = sessionStorage.getItem(key);
  sessionStorage.removeItem(key);
  if (!assistantId || !/^\d+$/.test(assistantId)) return null;
  return {
    name: 'captain_assistants_settings_shopify_catalog_index',
    params: { accountId, assistantId },
  };
};
