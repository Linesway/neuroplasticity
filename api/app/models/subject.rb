# A research subject that carries (or will carry) an implant.
class Subject < ApplicationRecord
  SPECIES = %w[pig sheep macaque human].freeze

  has_many :experiments, dependent: :restrict_with_error

  # Validations
  validates :name, presence: true, uniqueness: true
  validates :species, inclusion: { in: SPECIES }
  validate :implant_date_not_in_future

  private

  def implant_date_not_in_future
    return if implanted_on.blank? || implanted_on <= Date.current

    errors.add(:implanted_on, "can't be in the future")
  end
end
