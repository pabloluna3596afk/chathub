class DataExports::DownloadUrl
  def self.call(export, host: ENV.fetch('FRONTEND_URL'))
    raise Pundit::NotAuthorizedError unless export.requester_authorized?
    raise ActiveRecord::RecordNotFound unless export.downloadable?

    ActiveStorage::Current.set(url_options: { host: host }) do
      export.export_file.url(disposition: :attachment, expires_in: export.download_expires_in)
    end
  end
end
