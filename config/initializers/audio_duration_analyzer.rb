# The production image has no ffprobe, so Active Storage could not tell how long an audio lasts. The price and the
# automatic transcription depend on it, and voice notes state it in the file itself: Ogg (WhatsApp, Telegram) in the
# last page and MP4 (Instagram, Messenger) in the movie header. Other formats keep the Rails analyzer.
class AudioDurationAnalyzer < ActiveStorage::Analyzer::AudioAnalyzer
  OGG_TAIL_BYTES = 128.kilobytes
  OGG_UNKNOWN_POSITION = (2**64) - 1

  def metadata
    duration = download_blob_to_tempfile { |file| duration_of(file) }
    duration&.positive? ? { duration: duration.round(3) } : super
  end

  private

  def duration_of(file)
    file.binmode
    header = file.read(4096).to_s
    return ogg_duration(file, header) if header.start_with?('OggS')

    mp4_duration(file) if header.byteslice(4, 4) == 'ftyp'
  end

  def ogg_duration(file, header)
    rate, skipped = ogg_clock(header)
    position = ogg_last_position(file)
    (position - skipped).fdiv(rate) if rate&.positive? && position
  end

  # Opus always counts at 48 kHz and starts with samples that are not played.
  def ogg_clock(header)
    if (opus = header.index('OpusHead'))
      [48_000, header.byteslice(opus + 10, 2)&.unpack1('v').to_i]
    elsif (vorbis = header.index("\x01vorbis".b))
      [header.byteslice(vorbis + 12, 4)&.unpack1('V').to_i, 0]
    end
  end

  def ogg_last_position(file)
    file.seek([file.size - OGG_TAIL_BYTES, 0].max)
    tail = file.read.to_s
    page = tail.rindex('OggS')
    while page
      position = tail.byteslice(page + 6, 8)&.unpack1('Q<')
      return position if position && position != OGG_UNKNOWN_POSITION

      page = page.zero? ? nil : tail.rindex('OggS', page - 1)
    end
  end

  def mp4_duration(file)
    movie_end = enter_mp4_box(file, 'moov', file.size, 0)
    return unless movie_end && enter_mp4_box(file, 'mvhd', movie_end, file.pos)

    long_format = file.read(4).to_s.getbyte(0) == 1
    file.seek(long_format ? 16 : 8, IO::SEEK_CUR)
    timescale, length = file.read(12).to_s.unpack(long_format ? 'NQ>' : 'NN')
    length.fdiv(timescale) if length && timescale.positive?
  end

  # Leaves the file at the content of the box and returns where that box ends.
  def enter_mp4_box(file, name, limit, position)
    while position + 8 <= limit
      size, type = read_mp4_box(file, position, limit)
      return if size < 8
      return position + size if type == name

      position += size
    end
  end

  def read_mp4_box(file, position, limit)
    file.seek(position)
    size, type = file.read(8).to_s.unpack('Na4')
    size = file.read(8).to_s.unpack1('Q>') if size == 1
    size = limit - position if size&.zero?
    [size.to_i, type]
  end
end

Rails.application.config.active_storage.analyzers.unshift(AudioDurationAnalyzer)
