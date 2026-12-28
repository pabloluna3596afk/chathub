class CustomExceptions::InternalTask < CustomExceptions::Base
  def message
    I18n.t("internal_tasks.errors.#{@data.fetch(:reason)}")
  end

  def http_status
    :unprocessable_entity
  end
end
