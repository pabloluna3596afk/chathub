class CustomExceptions::ContactOwner < CustomExceptions::Base
  def initialize(data)
    @locale = I18n.locale
    super
  end

  def message
    I18n.t("contact_owner.#{@data.fetch(:reason)}", locale: @locale)
  end

  def http_status
    :unprocessable_entity
  end
end
