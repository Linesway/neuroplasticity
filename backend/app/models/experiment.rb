class Experiment < ApplicationRecord
  STATUSES = %w[planned running completed aborted].freeze

  belongs_to :subject
  belongs_to :owner, class_name: "User"
  has_many :recordings, dependent: :destroy
  has_many :audit_events, as: :target, dependent: :destroy

  validates :title, presence: true, length: { maximum: 200 }
  validates :status, inclusion: { in: STATUSES }

  # Scopes
  scope :active, -> { where(status: %w[planned running]) }
  scope :owned_by, ->(user) { where(owner: user) }
  scope :search, ->(query) { where("experiments.title ILIKE ?", "%#{sanitize_sql_like(query)}%") }
end
