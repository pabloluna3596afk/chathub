import { startShopifyHome } from '../shopify/home';
import '../shopify/visibility.css';

Promise.all(
  ['s-page', 's-button', 's-checkbox', 's-select'].map(tag =>
    customElements.whenDefined(tag)
  )
).then(() =>
  startShopifyHome(
    JSON.parse(document.getElementById('shopify-copy').textContent)
  )
);
