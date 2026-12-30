export const compareValues = (left, right, collator, descending = false) => {
  const leftMissing = left === null || left === undefined || left === '';
  const rightMissing = right === null || right === undefined || right === '';
  if (leftMissing || rightMissing) {
    return Number(leftMissing) - Number(rightMissing);
  }
  const comparison =
    typeof left === 'number' && typeof right === 'number'
      ? left - right
      : collator.compare(String(left), String(right));
  return descending ? -comparison : comparison;
};
