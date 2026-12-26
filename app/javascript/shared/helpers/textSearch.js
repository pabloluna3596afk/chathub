import { picoSearch as rankedSearch } from '@chatwoot/pico-search';

/**
 * Strips accents (á → a, ü → u, ñ → n) but keeps the case, which Pico Search
 * uses to find word starts. NFC input keeps its length, so indexes carry over.
 */
export const stripAccents = text =>
  String(text ?? '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .normalize('NFC');

/** Text as every search in the dashboard compares it: no accents, no case. */
export const normalizeSearchText = text => stripAccents(text).toLowerCase();

/** Whether `text` contains `query`, ignoring accents, case and outer spaces. */
export const includesText = (text, query) =>
  normalizeSearchText(text).includes(normalizeSearchText(query).trim());

/** Drop-in for Pico Search that also ignores accents. Returns the original records. */
export const picoSearch = (records, query, fields, options) => {
  if (typeof query !== 'string' || !query.trim()) return records;

  const names = fields.map(field =>
    typeof field === 'string' ? field : field.name
  );
  const originals = new Map();
  records.forEach(record => {
    const searchable = Object.fromEntries(
      names.map(name => [
        name,
        typeof record[name] === 'string' ? stripAccents(record[name]) : '',
      ])
    );
    originals.set(searchable, record);
  });

  return rankedSearch(
    [...originals.keys()],
    stripAccents(query),
    fields,
    options
  ).map(searchable => originals.get(searchable));
};
