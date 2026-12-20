# A multi-channel neural recording.
#
# Wire format of raw_data: interleaved little-endian signed 16-bit samples.
#   [ch0_t0, ch1_t0, ... chN_t0, ch0_t1, ch1_t1, ...]
# One "frame" = one sample from every channel = 2 * channel_count bytes.
class Recording < ApplicationRecord
  STATUSES = %w[pending processing ready failed].freeze
  BYTES_PER_SAMPLE = 2
  MAX_BYTES = 64.megabytes

  belongs_to :experiment

  # raw_data can be tens of MB. Never load it for list views.
  scope :without_raw_data, -> { select(column_names - ["raw_data"]) }

  validates :channel_count, numericality: { only_integer: true, in: 1..1024 }
  validates :sample_rate_hz, numericality: { only_integer: true, in: 1..100_000 }
  validates :status, inclusion: { in: STATUSES }
  validates :raw_data, presence: true
  validate :raw_data_is_whole_frames

  def frame_bytes = BYTES_PER_SAMPLE * channel_count
  def frame_count = raw_data.bytesize / frame_bytes
  def ready? = status == "ready"

  private

  def raw_data_is_whole_frames
    return if raw_data.blank? || channel_count.to_i <= 0
    return if (raw_data.bytesize % frame_bytes).zero?

    errors.add(:raw_data, "length #{raw_data.bytesize} is not a multiple of frame size #{frame_bytes}")
  end
end
