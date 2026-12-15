import { startShopifyHome } from '../shopify/home';
import '../shopify/visibility.css';

const content = document.getElementById('shopify-content');
const whenComponentsDefined = () => {
  const pendingComponents = new Set(
    Array.from(
      content.querySelectorAll(':not(:defined)'),
      element => element.localName
    )
  );
  return Promise.all(
    [...pendingComponents].map(tag => customElements.whenDefined(tag))
  );
};

whenComponentsDefined().then(async () => {
  await startShopifyHome(
    JSON.parse(document.getElementById('shopify-copy').textContent)
  );
  await whenComponentsDefined();
  content.setAttribute('aria-busy', 'false');
  content.hidden = false;
  document.getElementById('shopify-loading').hidden = true;
});
