require "test_helper"

# Scopes
class ExperimentTest < ActiveSupport::TestCase
  test ".active returns planned and running only" do
    planned = create_experiment(status: "planned")
    running = create_experiment(status: "running")
    create_experiment(status: "completed")
    create_experiment(status: "aborted")
    assert_equal [planned, running].sort_by(&:id), Experiment.active.order(:id).to_a
  end

  test ".owned_by filters by owner" do
    alice = create_user
    mine = create_experiment(owner: alice)
    create_experiment
    assert_equal [mine], Experiment.owned_by(alice).to_a
  end

  test ".search is case-insensitive substring match on title" do
    hit = create_experiment(title: "Cursor control, session 4")
    create_experiment(title: "Baseline noise")
    assert_equal [hit], Experiment.search("CURSOR").to_a
  end

  test ".search treats % and _ literally (no wildcard injection)" do
    literal = create_experiment(title: "100% success")
    create_experiment(title: "100 trials")
    assert_equal [literal], Experiment.search("100%").to_a
  end

  test "scopes chain" do
    alice = create_user
    hit = create_experiment(owner: alice, status: "running", title: "Grasp decoding")
    create_experiment(owner: alice, status: "completed", title: "Grasp decoding old")
    assert_equal [hit], Experiment.owned_by(alice).active.search("grasp").to_a
  end
end
