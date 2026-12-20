class User < ApplicationRecord
  ROLES = %w[scientist engineer admin].freeze

  has_secure_password
  has_secure_token :api_token

  has_many :experiments, foreign_key: :owner_id, inverse_of: :owner, dependent: :restrict_with_error

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :name, presence: true
  validates :email, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :role, inclusion: { in: ROLES }

  def admin? = role == "admin"
  def engineer? = role == "engineer"
  def scientist? = role == "scientist"
end
