# One attempt at the behavioural task: move the fingers to a target before the timeout.
class Trial < ApplicationRecord
  belongs_to :experiment

  validates :number, numericality: { only_integer: true }, uniqueness: { scope: :experiment_id }
  validates :start_s, :stop_s, numericality: true
  validate :stop_after_start

  def duration_s = stop_s - start_s

  private

  def stop_after_start
    errors.add(:stop_s, "must be after start_s") if start_s && stop_s && stop_s < start_s
  end
end
