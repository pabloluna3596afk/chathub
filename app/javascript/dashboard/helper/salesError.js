// Codes the Sales API answers with, and the text each one shows.
const ERROR_KEYS = {
  open_opportunity_exists: 'SALES_PIPELINE.OPEN_EXISTS',
  open_opportunity_restricted: 'SALES_PIPELINE.OPEN_RESTRICTED',
  opportunity_closed: 'SALES_PIPELINE.ALREADY_CHANGED',
  assignee_without_inbox_access: 'SALES_PIPELINE.OWNER_WITHOUT_ACCESS',
};

// Validation messages come translated from the server. Anything else is technical and is not shown.
export const salesErrorText = (
  error,
  t,
  fallback = 'SALES_PIPELINE.ACTION_ERROR'
) => {
  const { error: code, message } = error?.response?.data || {};
  return ERROR_KEYS[code] ? t(ERROR_KEYS[code]) : message || t(fallback);
};
