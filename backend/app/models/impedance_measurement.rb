# Electrode impedance measured at the start of a session. Rising impedance = tissue encapsulation.
class ImpedanceMeasurement < ApplicationRecord
  belongs_to :electrode
  belongs_to :experiment

  validates :ohms, numericality: { greater_than_or_equal_to: 0 }
end
