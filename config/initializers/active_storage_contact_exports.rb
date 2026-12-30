module ActiveStorageContactExportBlobGuard
  extend ActiveSupport::Concern

  included do
    before_action :reject_contact_export_blob
  end

  private

  def reject_contact_export_blob
    head :not_found if DataExports::Storage.contact_export_blobs.exists?(id: @blob.id)
  end
end

module ActiveStorageContactExportDiskGuard
  extend ActiveSupport::Concern

  included do
    before_action :reject_contact_export_key, only: :show
  end

  private

  def reject_contact_export_key
    verified_key = decode_verified_key
    head :not_found if verified_key && DataExports::Storage.contact_export_blobs.exists?(key: verified_key[:key])
  end
end

Rails.application.config.to_prepare do
  controllers = [ActiveStorage::Blobs::RedirectController, ActiveStorage::Blobs::ProxyController,
                 ActiveStorage::Representations::BaseController]
  controllers.each do |controller|
    controller.include(ActiveStorageContactExportBlobGuard) unless controller.include?(ActiveStorageContactExportBlobGuard)
  end
  unless ActiveStorage::DiskController.include?(ActiveStorageContactExportDiskGuard)
    ActiveStorage::DiskController.include(ActiveStorageContactExportDiskGuard)
  end
end
