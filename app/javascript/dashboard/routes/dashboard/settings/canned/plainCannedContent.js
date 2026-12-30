const customAttribute =
  /^(?:contact|conversation|company)\.custom_attribute(?:\[['"]?(.+?)['"]?\]|\.(.+))?$/;

const variableName = (path, labels) => {
  if (labels[path]) return labels[path];
  const match = path.match(customAttribute);
  if (match) {
    const key = match[1] || match[2];
    const label = labels['contact.custom_attribute'];
    return key ? `${label}: ${key}` : label;
  }
  return path.replace(/[._]/g, ' ');
};

/**
 * One line of a saved reply for a table cell: variables show their readable
 * name and the markdown marks are dropped.
 */
export const plainCannedContent = (content, labels = {}) =>
  String(content || '')
    .replace(/\{\{([^{}]+)\}\}/g, (_, path) =>
      variableName(path.trim(), labels)
    )
    .replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')
    .replace(/[*`~]+/g, '')
    .replace(/\s+/g, ' ')
    .trim();
