// The API sends "650.0"; every screen shows two decimals.
export const amountToField = amount =>
  amount === null || amount === undefined || amount === ''
    ? ''
    : Number(amount).toFixed(2);

// null: left empty. undefined: not an amount the API accepts (up to 9999999.99, two decimals).
export const amountFromField = text => {
  const value = String(text ?? '')
    .trim()
    .replace(',', '.');
  if (!value) return null;
  return /^\d{1,7}(\.\d{1,2})?$/.test(value) ? Number(value) : undefined;
};
