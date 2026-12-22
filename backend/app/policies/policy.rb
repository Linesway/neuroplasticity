# Authorization rules in one place: "can USER do ACTION to RECORD?"
module Policy
  module_function

  def can?(user, action, record)
    return false unless user
    return true if user.admin?

    case [action, record]
    in [:update, Experiment] then record.owner_id == user.id
    in [:update, Subject] then user.scientist?
    in [:create, Part] | [:transition, WorkOrder] | [:create, WorkOrder] then user.engineer?
    in [:create, Recording] then record.experiment.owner_id == user.id
    else false
    end
  end
end
