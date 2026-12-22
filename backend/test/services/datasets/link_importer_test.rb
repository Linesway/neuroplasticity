require "test_helper"

class Datasets::LinkImporterTest < ActiveSupport::TestCase
  setup { @dir = Pathname(Dir.mktmpdir) }
  teardown { FileUtils.rm_rf(@dir) }

  # A 2-channel, 4-bin session shaped exactly like tools/link_import output.
  def write_bundle(date: "2020-01-27", impedance: 100_000.0)
    dir = @dir.join(date).tap(&:mkpath)
    meta = {
      source: { dandiset: "001201", path: "sub-Monkey-N/x.nwb", url: "https://dandiarchive.org/dandiset/001201", license: "CC-BY-4.0" },
      subject: { id: "Monkey N", species: "Macaca mulatta", sex: "M", date_of_birth: "2012-05-26" },
      session: { identifier: "#{date}_CO_nwb", date:, description: "Neural and behavioral data", task: "Center-out", institution: "U", lab: "L" },
      bin_s: 0.02, frames: 4,
      recordings: [
        { kind: "threshold_crossings", file: "tc.i16", channels: 2, units: "spikes/bin", scale: 1.0 },
        { kind: "kinematics", file: "kin.i16", channels: 1, units: "flexion", scale: 1e-4, channel_names: ["index position"] }
      ],
      electrodes: [0, 1].map { |c| { channel: c, array: "Lateral", row: 0, col: c, bank: "A", pin: c, location: "M1", impedance_ohm: impedance } },
      trials: [{ number: 1, run_id: 1, start_s: 0.0, stop_s: 0.04, index_target: 0.5, mrs_target: 0.5, target_style: "CO", timeout_ms: 10_000 }]
    }
    dir.join("session.json").write(meta.to_json)
    dir.join("tc.i16").binwrite([0, 1, 2, 0, 1, 0, 0, 3].pack("s<*"))
    dir.join("kin.i16").binwrite([0, 5000, 10_000, 5000].pack("s<*"))
  end

  test "imports subject, electrodes, experiment, trials, impedances and processed recordings" do
    write_bundle
    assert_equal [:imported], Datasets::LinkImporter.new(@dir, log: nil).call

    subject = Subject.find_by!(name: "Monkey N")
    assert_equal "macaque", subject.species
    assert_equal 2, subject.electrodes.count
    experiment = subject.experiments.sole
    assert_equal Date.new(2020, 1, 27), experiment.performed_on
    assert_equal 1, experiment.trials.count
    assert_equal [100_000.0] * 2, experiment.impedance_measurements.pluck(:ohms)

    tc, kin = experiment.recordings.order(:id).to_a
    assert_equal %w[ready ready], [tc.status, kin.status]
    assert_equal 50, tc.sample_rate_hz
    assert_equal [3, 4], tc.stats.map { |s| s["spike_count"] }
    assert_in_delta 1.0, kin.stats.first["max"]
    assert_equal ["index position"], kin.channel_names
  end

  test "is idempotent and shares one subject across sessions" do
    write_bundle
    write_bundle(date: "2020-02-03", impedance: nil)
    importer = Datasets::LinkImporter.new(@dir, log: nil)
    assert_equal %i[imported imported], importer.call
    assert_equal %i[skipped skipped], importer.call
    assert_equal 1, Subject.count
    assert_equal 2, Experiment.count
    assert_equal 2, ImpedanceMeasurement.count # the second session measured none
  end
end
