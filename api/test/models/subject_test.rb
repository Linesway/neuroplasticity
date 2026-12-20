require "test_helper"

# Model validations
class SubjectTest < ActiveSupport::TestCase
  test "valid subject" do
    assert Subject.new(name: "Juniper", species: "macaque").valid?
  end

  test "requires a name" do
    s = Subject.new(species: "pig")
    assert_not s.valid?
    assert_includes s.errors[:name], "can't be blank"
  end

  test "names are unique" do
    create_subject(name: "Clover")
    assert_not Subject.new(name: "Clover", species: "pig").valid?
  end

  test "species must be from the allowed list" do
    s = Subject.new(name: "X", species: "dragon")
    assert_not s.valid?
    assert s.errors[:species].any?
  end

  test "implant date cannot be in the future" do
    s = Subject.new(name: "X", species: "pig", implanted_on: Date.current + 1)
    assert_not s.valid?
    assert_includes s.errors[:implanted_on], "can't be in the future"
    s.implanted_on = Date.current
    assert s.valid?
  end

  test "cannot delete a subject that has experiments" do
    exp = create_experiment
    assert_not exp.subject.destroy
    assert Subject.exists?(exp.subject.id)
  end
end
