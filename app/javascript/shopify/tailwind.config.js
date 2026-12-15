import config from '../../../tailwind.config';

export default {
  ...config,
  content: ['./app/views/shopify/**/*.erb'],
  corePlugins: ['display'],
};
