# Loads bundles made by tools/link_import (DANDI 001201, "LINK") into the lab tables:
#   subject "Monkey N" + 96 electrodes, one experiment per session, its trials,
#   per-session impedances, and three recordings (spike counts, spiking band power, finger kinematics).
# Idempotent: a session whose experiment already exists is skipped.
module Datasets
  class LinkImporter
    OWNER_EMAIL = "chestek-lab@dandi.example"
    SPECIES = { "Macaca mulatta" => "macaque" }.freeze

    def initialize(root, log: $stdout)
      @root = Pathname(root)
      @log = log
    end

    def call
      dirs = @root.children.select { |d| d.join("session.json").file? }.sort
      raise ArgumentError, "no session bundles in #{@root}" if dirs.empty?

      dirs.each_with_index.map do |dir, i|
        result = import_session(dir)
        @log&.puts "[#{i + 1}/#{dirs.size}] #{dir.basename}: #{result}"
        result
      end
    end

    def import_session(dir)
      meta = JSON.parse(dir.join("session.json").read)
      external_id = "dandi:#{meta.dig('source', 'dandiset')}/#{meta.dig('session', 'identifier')}"
      return :skipped if Experiment.exists?(external_id:)

      experiment = nil
      ActiveRecord::Base.transaction do
        subject = find_subject(meta)
        electrodes = sync_electrodes(subject, meta["electrodes"])
        experiment = create_experiment(subject, meta, external_id)
        import_impedances(experiment, electrodes, meta["electrodes"])
        import_trials(experiment, meta["trials"])
        import_recordings(experiment, dir, meta)
      end
      experiment.recordings.ids.each { |id| ProcessRecordingJob.perform_now(id) }
      :imported
    end

    private

    def owner
      @owner ||= User.find_or_create_by!(email: OWNER_EMAIL) do |u|
        u.assign_attributes(name: "Chestek Lab (DANDI import)", role: "scientist", password: SecureRandom.hex(24))
      end
    end

    def find_subject(meta)
      s = meta["subject"]
      Subject.find_or_create_by!(external_id: "dandi:#{meta.dig('source', 'dandiset')}/#{s['id']}") do |subject|
        subject.assign_attributes(
          name: s["id"], species: SPECIES.fetch(s["species"], "macaque"), sex: s["sex"], born_on: s["date_of_birth"],
          notes: "Two Utah arrays (Lateral and Medial, 96 recorded channels) in the hand area of primary motor cortex. " \
                 "Source: #{meta.dig('session', 'lab')}, #{meta.dig('session', 'institution')}, via DANDI #{meta.dig('source', 'dandiset')} (#{meta.dig('source', 'license')})."
        )
      end
    end

    def sync_electrodes(subject, rows)
      existing = subject.electrodes.index_by(&:channel)
      rows.to_h do |e|
        electrode = existing[e["channel"]] || subject.electrodes.create!(
          channel: e["channel"], array_name: e["array"], row: e["row"], col: e["col"],
          bank: e["bank"], pin: e["pin"], location: e["location"]
        )
        [e["channel"], electrode]
      end
    end

    def create_experiment(subject, meta, external_id)
      session = meta["session"]
      Experiment.create!(
        subject:, owner:, external_id:, status: "completed",
        title: "#{session['task']} finger task · #{session['date']}",
        task: session["task"], performed_on: session["date"],
        source_url: meta.dig("source", "url"),
        notes: "#{session['description']}. #{meta['trials'].size} trials, #{(meta['frames'] * meta['bin_s'] / 60).round(1)} min. " \
               "Recorded by #{session['lab']}, #{session['institution']}. File: #{meta.dig('source', 'path')}."
      )
    end

    def import_impedances(experiment, electrodes, rows)
      measured = rows.select { |e| e["impedance_ohm"] }
      return if measured.empty?

      ImpedanceMeasurement.insert_all!(measured.map { |e| { experiment_id: experiment.id, electrode_id: electrodes.fetch(e["channel"]).id, ohms: e["impedance_ohm"] } })
    end

    def import_trials(experiment, trials)
      return if trials.empty?

      Trial.insert_all!(trials.map do |t|
        t.slice("number", "run_id", "start_s", "stop_s", "index_target", "mrs_target", "target_style", "timeout_ms").merge("experiment_id" => experiment.id)
      end)
    end

    def import_recordings(experiment, dir, meta)
      rate = (1 / meta["bin_s"]).round
      meta["recordings"].each do |r|
        experiment.recordings.create!(
          kind: r["kind"], units: r["units"], scale: r["scale"], channel_names: r["channel_names"] || [],
          channel_count: r["channels"], sample_rate_hz: rate, raw_data: dir.join(r["file"]).binread
        )
      end
    end
  end
end
