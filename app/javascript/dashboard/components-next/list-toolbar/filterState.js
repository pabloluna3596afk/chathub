// A filter is described as:
// { key, label, icon, options: [{ value, label, count?, section? }], value,
//   multiple?, defaultValue?, persistent? }
// `persistent` marks a control such as the sort order: it shows its value like a
// filter, but it does not narrow the list and "Clear all" keeps it.
export const FILTER_DEFAULT = 'all';

export const SECTION_TITLE_CLASS =
  'm-0 truncate px-2.5 py-1.5 text-xs leading-4 text-n-slate-11';

const defaultOf = ({ defaultValue = FILTER_DEFAULT }) => defaultValue;

export const emptyValue = filter => (filter.multiple ? [] : defaultOf(filter));

export const hasValue = filter =>
  filter.multiple
    ? filter.value.length > 0
    : filter.value !== defaultOf(filter);

export const isNarrowing = filter => !filter.persistent && hasValue(filter);

export const singleSelectedOption = filter => {
  const values = [filter.value].flat();
  return values.length === 1
    ? filter.options.find(option => option.value === values[0])
    : undefined;
};

// Several values keep the order in which they were marked.
export const selectedLabels = filter =>
  [filter.value]
    .flat()
    .map(value => filter.options.find(option => option.value === value)?.label)
    .filter(Boolean);

export const nextValue = (filter, value) => {
  if (!filter.multiple) return value;
  return filter.value.includes(value)
    ? filter.value.filter(item => item !== value)
    : [...filter.value, value];
};

const toMenuItem = (filter, option) => {
  const isChecked = [filter.value].flat().includes(option.value);
  return {
    ...option,
    action: filter.key,
    role: filter.multiple ? 'menuitemcheckbox' : 'menuitemradio',
    isChecked,
    isSelected: !filter.multiple && isChecked,
  };
};

// Options that share a `section` are listed together under that title.
export const menuSections = filter => {
  const sections = [];
  filter.options.forEach(option => {
    const title = option.section || '';
    let section = sections.find(item => item.title === title);
    if (!section) {
      section = { title, titleClass: SECTION_TITLE_CLASS, items: [] };
      sections.push(section);
    }
    section.items.push(toMenuItem(filter, option));
  });
  return sections;
};
