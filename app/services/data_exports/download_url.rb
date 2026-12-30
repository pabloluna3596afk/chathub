class DataExports::DownloadUrl
  def self.call(export, host: ENV.fetch('FRONTEND_URL'))
    raise Pundit::NotAuthorizedError unless export.requester_authorized?
    raise ActiveRecord::RecordNotFound unless export.downloadable?

    if export.data_type == 'contacts'
      return Rails.application.routes.url_helpers.data_export_file_url(
        export.id, token: export.signed_id(purpose: :contact_export, expires_in: export.download_expires_in), host: host
      )
    end

    ActiveStorage::Current.set(url_options: { host: host }) do
      export.export_file.url(disposition: :attachment, expires_in: export.download_expires_in)
    end
  end
end
