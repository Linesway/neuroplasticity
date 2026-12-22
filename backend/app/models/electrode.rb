# One recording site on an implanted array. Geometry is fixed for the life of the implant.
class Electrode < ApplicationRecord
  belongs_to :subject
  has_many :impedance_measurements, dependent: :delete_all

  validates :channel, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, uniqueness: { scope: :subject_id }
  validates :array_name, presence: true
  validates :row, :col, numericality: { only_integer: true }
end
