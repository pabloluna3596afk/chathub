import { describe, expect, it } from 'vitest';
import salesPipeline from './salesPipeline.routes';

describe('sales pipeline settings route', () => {
  it('requires administrator permission and the sales pipeline feature flag', () => {
    const route = salesPipeline.routes[0].children[0];
    expect(route.name).toBe('settings_sales_pipeline');
    expect(route.meta.permissions).toEqual(['administrator']);
    expect(route.meta.featureFlag).toBe('sales_pipeline');
  });
});
