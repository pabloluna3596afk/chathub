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

export const formatSaleAmount = (amount, currency = 'USD', locale = 'en') => {
  if (amount === null || amount === undefined || amount === '')
    return { symbol: '', number: '', text: '' };

  const parts = new Intl.NumberFormat(locale.replace('_', '-'), {
    style: 'currency',
    currency,
    currencyDisplay: 'narrowSymbol',
    useGrouping: true,
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  }).formatToParts(Number(amount));
  const symbol = parts.find(part => part.type === 'currency').value;
  const number = parts
    .filter(part => !['currency', 'literal'].includes(part.type))
    .map(part => part.value)
    .join('');
  return { symbol, number, text: `${symbol}${number}` };
};
