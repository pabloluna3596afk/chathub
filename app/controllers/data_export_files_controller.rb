class DataExportFilesController < ApplicationController
  include ActionController::Live

  def show
    export = DataExport.find_signed(params[:token], purpose: :contact_export)
    raise ActiveRecord::RecordNotFound unless export && export.id.to_s == params[:id] && export.data_type == 'contacts'
    raise ActiveRecord::RecordNotFound unless export.requester_authorized? && export.downloadable?

    response.headers['Cache-Control'] = 'no-store'
    blob = export.export_file.blob
    send_stream(filename: blob.filename.to_s, type: blob.content_type, disposition: 'attachment') do |stream|
      blob.download { |chunk| stream.write(chunk) }
    end
  end
end
