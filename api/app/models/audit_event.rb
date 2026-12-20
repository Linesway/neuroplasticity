class AuditEvent < ApplicationRecord
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :target, polymorphic: true

  validates :action, presence: true

  # Append-only: an audit log you can edit is not an audit log.
  before_update { raise ActiveRecord::ReadOnlyRecord, "audit events are immutable" }

  def self.record!(actor:, target:, action:, data: {})
    create!(actor:, target:, action:, data:)
  end
end
