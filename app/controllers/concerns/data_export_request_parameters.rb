module DataExportRequestParameters
  private

  def export_request_parameters
    return request.request_parameters unless request.content_mime_type == Mime[:json]

    # Rails wraps resource JSON for create/update; exports validate the original flat body.
    parameters = request.raw_post.empty? ? {} : ActiveSupport::JSON.decode(request.raw_post)
    return parameters if parameters.is_a?(Hash)

    raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_request')
  end
end
