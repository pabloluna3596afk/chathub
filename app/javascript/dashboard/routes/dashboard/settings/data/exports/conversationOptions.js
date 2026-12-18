import filterQueryGenerator from 'dashboard/helper/filterQueryGenerator';

export const conversationExportOptions = ({
  activeFolder,
  appliedFilters,
  listFilters,
  columns,
  format,
  history,
}) => {
  let selection;
  if (activeFolder?.query) {
    selection = { payload: activeFolder.query.payload };
  } else if (appliedFilters.length) {
    selection = filterQueryGenerator(appliedFilters);
  } else {
    const filters = Object.fromEntries(
      Object.entries(listFilters).filter(
        ([, value]) => value !== undefined && value !== null && value !== ''
      )
    );
    ['inbox_id', 'team_id'].forEach(key => {
      if (key in filters) filters[key] = Number(filters[key]);
    });
    selection = { list_filters: filters };
  }
  return {
    data_type: 'conversations',
    ...selection,
    columns,
    export_format: format,
    include_message_history: history,
  };
};
