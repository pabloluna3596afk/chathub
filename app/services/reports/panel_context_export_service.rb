class Reports::PanelContextExportService < Reports::PanelExportService
  private

  def add_widget_sheet(workbook, widget, index)
    super
    sheet = Exports::SafeCell.sheet(workbook.worksheets.last)
    context = widget.fetch(:context, {}).with_indifferent_access
    add_result_rows(sheet, widget)
    add_context_rows(sheet, context)
  end

  def add_result_rows(sheet, widget)
    sheet.add_row ['Estado', widget[:state]]
    sheet.add_row ['Unidad', widget[:unit]]
    sheet.add_row ['Muestras', widget[:samples]] if widget.key?(:samples)
    sheet.add_row ['Resultado', 'Sin datos para este período'] if widget[:state] == 'empty'
    sheet.add_row ['Alcance de totales', widget[:totals_scope]] if widget[:totals_scope]
    sheet.add_row ['Categorías omitidas', widget[:omitted_categories]] if widget[:omitted_categories].to_i.positive?
    sheet.add_row ['Registros sin fecha válida', widget[:excluded_dates]] if widget[:excluded_dates].to_i.positive?
  end

  def add_context_rows(sheet, context)
    sheet.add_row ['Filtros base', context[:filter_scope]]
    sheet.add_row ['Condiciones efectivas (valores actuales)', context[:filters].to_json]
    sheet.add_row ['Selecciones', context[:display_values].to_json]
    sheet.add_row ['Cambios temporales', context[:overrides].to_json]
    add_date_rows(sheet, context)
  end

  def add_date_rows(sheet, context)
    sheet.add_row ['Fecha usada', context[:date_basis], context[:date_attribute]]
    sheet.add_row ['Desde', format_zoned(context[:since], context[:timezone])]
    sheet.add_row ['Hasta', format_zoned(context[:until], context[:timezone])]
    sheet.add_row ['Zona', context[:timezone]]
    sheet.add_row ['Horario laboral', context[:business_hours] ? 'Sí' : 'No']
    sheet.add_row ['Calculado', context[:calculated_at]]
  end

  def format_unix_date(value)
    format_zoned(value, @result[:timezone])
  end

  def format_zoned(value, zone)
    return '' if value.nil?

    Time.at(value).in_time_zone(zone).iso8601
  end
end
