// Codes the Sales API answers with, and the text each one shows.
const ERROR_KEYS = {
  open_opportunity_exists: 'SALES_PIPELINE.OPEN_EXISTS',
  open_opportunity_restricted: 'SALES_PIPELINE.OPEN_RESTRICTED',
  opportunity_closed: 'SALES_PIPELINE.ALREADY_CHANGED',
  assignee_without_inbox_access: 'SALES_PIPELINE.OWNER_WITHOUT_ACCESS',
};

export const salesErrorText = (error, t) => {
  const code = error.response?.data?.error;
  return ERROR_KEYS[code]
    ? t(ERROR_KEYS[code])
    : code || error.response?.data?.message || error.message;
};
