import { startShopifyHome } from '../shopify/home';
import '../shopify/visibility.css';

const content = document.getElementById('shopify-content');
const pendingComponents = new Set(
  Array.from(
    content.querySelectorAll(':not(:defined)'),
    element => element.localName
  )
);

Promise.all(
  [...pendingComponents].map(tag => customElements.whenDefined(tag))
).then(() => {
  content.setAttribute('aria-busy', 'false');
  content.hidden = false;
  document.getElementById('shopify-loading').hidden = true;
  startShopifyHome(
    JSON.parse(document.getElementById('shopify-copy').textContent)
  );
});
