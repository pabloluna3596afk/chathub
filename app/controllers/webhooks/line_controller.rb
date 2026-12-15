class Webhooks::LineController < ActionController::API
  before_action :verify_signature!

  def process_payload
    Webhooks::LineEventsJob.perform_later(params: { line_channel_id: request.path_parameters[:line_channel_id] },
                                          signature: request.headers['x-line-signature'], post_body: request.raw_post)
    head :ok
  end

  private

  def verify_signature!
    channel = Channel::Line.find_by(line_channel_id: request.path_parameters[:line_channel_id])
    return head :unauthorized unless channel

    signature = request.headers['x-line-signature']
    expected = Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', channel.line_channel_secret, request.raw_post))
    head :unauthorized unless signature.present? && ActiveSupport::SecurityUtils.secure_compare(expected, signature)
  end
end
