import { flushPromises } from '@vue/test-utils';

const { startShopifyHome } = vi.hoisted(() => ({ startShopifyHome: vi.fn() }));
vi.mock('../home', () => ({ startShopifyHome }));
vi.mock('../visibility.css', () => ({}));

beforeEach(() => {
  vi.resetModules();
  startShopifyHome.mockReset();
  document.body.innerHTML = `
    <div id="shopify-loading" role="status">Loading…</div>
    <div id="shopify-content" hidden aria-busy="true">
      <s-app-nav><s-link>Home</s-link></s-app-nav>
      <s-page><s-banner></s-banner><s-banner></s-banner><s-modal><s-button>Confirm</s-button></s-modal></s-page>
    </div>
    <script id="shopify-copy" type="application/json">{"page":"privacy"}</script>`;
});

afterEach(() => {
  vi.restoreAllMocks();
});

it('keeps content hidden until every rendered custom element is defined, including nested components', async () => {
  const definitions = new Map();
  const promises = new Map();
  vi.spyOn(customElements, 'whenDefined').mockImplementation(tag => {
    if (!promises.has(tag)) {
      promises.set(
        tag,
        new Promise(resolve => {
          definitions.set(tag, resolve);
        })
      );
    }
    return promises.get(tag);
  });

  await import('../../entrypoints/shopify');
  expect([...definitions.keys()].sort()).toEqual(
    ['s-app-nav', 's-banner', 's-button', 's-link', 's-modal', 's-page'].sort()
  );

  definitions.forEach((resolve, tag) => {
    if (tag !== 's-modal') resolve();
  });
  await flushPromises();
  expect(document.getElementById('shopify-content').hidden).toBe(true);
  expect(
    document.getElementById('shopify-content').getAttribute('aria-busy')
  ).toBe('true');
  expect(document.getElementById('shopify-loading').hidden).toBe(false);
  expect(startShopifyHome).not.toHaveBeenCalled();

  definitions.get('s-modal')();
  await flushPromises();
  await vi.waitFor(() => {
    expect(document.getElementById('shopify-content').hidden).toBe(false);
  });
  expect(
    document.getElementById('shopify-content').getAttribute('aria-busy')
  ).toBe('false');
  expect(document.getElementById('shopify-loading').hidden).toBe(true);
  expect(startShopifyHome).toHaveBeenCalledExactlyOnceWith({ page: 'privacy' });
});

it('keeps the loader visible until the initial connection presentation is ready', async () => {
  vi.spyOn(customElements, 'whenDefined').mockResolvedValue(undefined);
  let ready;
  startShopifyHome.mockImplementation(
    () =>
      new Promise(resolve => {
        ready = resolve;
      })
  );

  await import('../../entrypoints/shopify');
  await flushPromises();
  expect(document.getElementById('shopify-content').hidden).toBe(true);
  expect(document.getElementById('shopify-loading').hidden).toBe(false);
  ready();
  await vi.waitFor(() => {
    expect(document.getElementById('shopify-content').hidden).toBe(false);
  });
  expect(startShopifyHome).toHaveBeenCalledExactlyOnceWith({ page: 'privacy' });
  expect(
    document.getElementById('shopify-content').getAttribute('aria-busy')
  ).toBe('false');
});

it('waits for components added while initializing notifications before revealing the page', async () => {
  let defineAddedComponent;
  vi.spyOn(customElements, 'whenDefined').mockImplementation(tag => {
    if (tag !== 's-added-preview') return Promise.resolve();
    return new Promise(resolve => {
      defineAddedComponent = resolve;
    });
  });
  startShopifyHome.mockImplementation(() => {
    document
      .getElementById('shopify-content')
      .insertAdjacentHTML(
        'beforeend',
        '<s-added-preview>Preview</s-added-preview>'
      );
  });
  await import('../../entrypoints/shopify');
  await vi.waitFor(() => expect(defineAddedComponent).toBeDefined());
  expect(document.getElementById('shopify-content').hidden).toBe(true);
  defineAddedComponent();
  await vi.waitFor(() =>
    expect(document.getElementById('shopify-content').hidden).toBe(false)
  );
});
