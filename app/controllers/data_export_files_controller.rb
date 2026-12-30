class DataExportFilesController < ApplicationController
  include ActionController::Live
  include BrowserAuthentication

  before_action :set_export
  before_action :authenticate_reader

  def show
    response.headers['Cache-Control'] = 'no-store'
    blob = @export.export_file.blob
    send_stream(filename: blob.filename.to_s, type: blob.content_type, disposition: 'attachment') do |stream|
      blob.download { |chunk| stream.write(chunk) }
    end
  end

  private

  def set_export
    @export = DataExport.find_signed(params[:token], purpose: :contact_export)
    raise ActiveRecord::RecordNotFound unless @export && @export.id.to_s == params[:id]
    raise ActiveRecord::RecordNotFound unless @export.requester_authorized? && @export.downloadable?
  end

  def authenticate_reader
    credentials = browser_credentials
    credentials&.each { |key, value| request.headers[key] ||= value } unless credentials == false
    reader = set_user_by_token(:user)
    return redirect_to("/app/accounts/#{@export.account_id}/settings/data/exports/#{@export.id}") unless reader

    raise ActiveRecord::RecordNotFound unless reader.id == @export.initiated_by_id
  end
end
