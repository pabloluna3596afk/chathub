import { frontendURL } from '../../../helper/URLHelper';
import SalesPipeline from './SalesPipeline.vue';
import { FEATURE_FLAGS } from '../../../featureFlags';

const salesPipelineMeta = {
  featureFlag: FEATURE_FLAGS.SALES_PIPELINE,
  permissions: ['administrator', 'agent'],
};

export const routes = [
  {
    path: frontendURL('accounts/:accountId/sales'),
    name: 'sales_dashboard_index',
    component: SalesPipeline,
    meta: salesPipelineMeta,
  },
  {
    path: frontendURL('accounts/:accountId/sales/board'),
    name: 'sales_dashboard_board',
    component: SalesPipeline,
    meta: salesPipelineMeta,
  },
];
