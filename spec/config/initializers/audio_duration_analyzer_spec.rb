require 'rails_helper'

RSpec.describe AudioDurationAnalyzer do
  def duration_of(content, filename: 'voice.ogg', content_type: 'audio/ogg')
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new(content), filename: filename, content_type: content_type, identify: false)
    blob.analyze
    blob.reload.metadata['duration']
  end

  def ogg_page(position, body)
    "OggS\0\0".b + [position].pack('Q<') + ("\0" * 12).b + [1, body.bytesize].pack('CC') + body
  end

  let(:opus_head) { 'OpusHead'.b + [1, 1, 312, 16_000, 0, 0].pack('CCvVvC') }

  it 'reads a WhatsApp voice note' do
    voice = ogg_page(0, opus_head) + ogg_page(48_000, 'a') + ogg_page((48_000 * 31) + 312, 'b')
    expect(duration_of(voice)).to eq(31.0)
  end

  it 'reads a real Ogg file' do
    expect(duration_of(Rails.root.join('spec/assets/sample.ogg').binread)).to be_between(0.1, 600)
  end

  it 'reads the movie header of an MP4 audio' do
    mvhd = [108, 'mvhd', 0, 0, 0, 1000, 61_500].pack('Na4N5') + ("\0" * 80).b
    file = [16, 'ftyp', 'M4A ', 0].pack('Na4a4N') + [8, 'free'].pack('Na4') + [8 + mvhd.bytesize, 'moov'].pack('Na4') + mvhd
    expect(duration_of(file, filename: 'voice.m4a', content_type: 'audio/mp4')).to eq(61.5)
  end

  it 'leaves the duration unknown for damaged files' do
    ['OggS', 'nonsense', [0, 'ftyp'].pack('Na4')].each { |content| expect(duration_of(content)).to be_nil }
  end

  it 'tells the dashboard once the duration is known' do
    message = create(:message)
    file = { io: Rails.root.join('spec/assets/sample.ogg').open, filename: 'v.ogg', content_type: 'audio/ogg' }
    attachment = message.attachments.create!(account: message.account, file_type: :audio, file: file)
    allow(Rails.configuration.dispatcher).to receive(:dispatch)

    ActiveStorage::Blob.find(attachment.file.blob.id).analyze

    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with('message.updated', anything, hash_including(message: message))
  end
end
