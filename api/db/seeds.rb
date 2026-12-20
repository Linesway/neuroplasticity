# Realistic-ish demo data. Run with:  docker compose run --rm api bin/rails db:seed
# Idempotent: safe to run twice. Never runs in test (db:prepare seeds new databases).
return if Rails.env.test?

puts "Seeding..."

users = {
  ada: User.find_or_create_by!(email: "ada@lab.test") { |u| u.assign_attributes(name: "Ada (scientist)", role: "scientist", password: "password") },
  bob: User.find_or_create_by!(email: "bob@lab.test") { |u| u.assign_attributes(name: "Bob (engineer)", role: "engineer", password: "password") },
  root: User.find_or_create_by!(email: "admin@lab.test") { |u| u.assign_attributes(name: "Admin", role: "admin", password: "password") }
}

subjects = [%w[Juniper macaque], %w[Clover pig], %w[Maple pig]].map do |name, species|
  Subject.find_or_create_by!(name:) { |s| s.assign_attributes(species:, implanted_on: Date.current - rand(30..400)) }
end

experiments = [
  ["Center-out cursor task, day 12", "running"],
  ["Baseline impedance + noise floor", "completed"],
  ["Motor imagery calibration", "planned"]
].each_with_index.map do |(title, status), i|
  Experiment.find_or_create_by!(title:) { |e| e.assign_attributes(subject: subjects[i % subjects.size], owner: users[:ada], status:) }
end

# ---- Synthetic neural recording --------------------------------------------
# 16 channels @ 20 kHz for 3 s. Each channel: gaussian noise + a few neurons
# firing at different rates, each with a biphasic spike waveform. Channel 15
# is a "dead" electrode (flat line) so the stats page has something to flag.
def synth_recording(channels:, rate:, seconds:)
  n = rate * seconds
  rng = Random.new(42)
  gauss = -> { Math.sqrt(-2 * Math.log(1 - rng.rand)) * Math.cos(2 * Math::PI * rng.rand) }
  waveform = [0, -40, -120, -200, -150, -60, 20, 60, 70, 55, 35, 18, 8, 3] # ~0.7 ms at 20 kHz
  data = Array.new(channels) do |c|
    next Array.new(n, 0) if c == channels - 1

    sig = Array.new(n) { (gauss.call * 12).round }
    rate_hz = 5 + (c * 3) # channel c's neuron fires at 5..50 Hz
    t = 0
    loop do
      t += (-Math.log(1 - rng.rand) / rate_hz * rate).ceil + 20 # Poisson process + refractory
      break if t + waveform.size >= n

      amp = 0.7 + rng.rand * 0.6
      waveform.each_with_index { |w, k| sig[t + k] += (w * amp).round }
    end
    sig.map { |x| x.clamp(-32_768, 32_767) }
  end
  data.transpose.flatten.pack("s<*")
end

exp = experiments.first
if exp.recordings.none?
  print "  generating synthetic recording (16ch x 20kHz x 3s)... "
  rec = exp.recordings.create!(channel_count: 16, sample_rate_hz: 20_000, raw_data: synth_recording(channels: 16, rate: 20_000, seconds: 3))
  ProcessRecordingJob.perform_now(rec.id)
  puts rec.reload.status
end

# ---- Telemetry: 3 implants x 3 metrics x 48 h at 1/min ---------------------
if TelemetryReading.none?
  print "  generating telemetry... "
  start = 48.hours.ago.beginning_of_minute
  %w[implant-001 implant-002 implant-003].each_with_index do |dev, d|
    rows = (0...(48 * 60)).flat_map do |m|
      t = (start + m.minutes).iso8601
      hours = m / 60.0
      [
        { device_id: dev, metric: "battery_mv", value: (4150 - ((m % 720) * 0.6) - d * 20 + rand(-3.0..3.0)).round(1), recorded_at: t },
        { device_id: dev, metric: "temp_c", value: (37.0 + 0.3 * Math.sin(hours / 24 * 2 * Math::PI) + rand(-0.05..0.05)).round(3), recorded_at: t },
        { device_id: dev, metric: "link_rssi_dbm", value: (-55 - d * 4 + rand(-6.0..6.0)).round(1), recorded_at: t }
      ]
    end
    rows.each_slice(TelemetryReading::MAX_BATCH) { |batch| TelemetryReading.ingest!(batch) }
  end
  puts TelemetryReading.count
end

# ---- ERP: an implant BOM ---------------------------------------------------
parts = {
  "IMPLANT-V1" => ["Implant assembly", 0],
  "THREAD-ASSY" => ["Electrode thread assembly", 40],
  "ELECTRODE" => ["Thin-film electrode", 3000],
  "POLYIMIDE" => ["Polyimide film (cm2)", 500],
  "ASIC" => ["Neural recording ASIC", 6],
  "BATTERY" => ["Li-ion cell", 10],
  "ENCLOSURE" => ["Hermetic enclosure", 4],
  "COIL" => ["Inductive charging coil", 8]
}.to_h { |sku, (name, qty)| [sku, Part.find_or_create_by!(sku:) { |p| p.assign_attributes(name:, quantity_on_hand: qty) }] }

{
  "IMPLANT-V1" => { "THREAD-ASSY" => 64, "ASIC" => 4, "BATTERY" => 1, "ENCLOSURE" => 1, "COIL" => 1 },
  "THREAD-ASSY" => { "ELECTRODE" => 16, "POLYIMIDE" => 1 }
}.each do |parent, kids|
  kids.each do |child, quantity|
    BomLine.find_or_create_by!(parent_part: parts[parent], child_part: parts[child]) { |l| l.quantity = quantity }
  end
end

if WorkOrder.none?
  WorkOrder.create!(part: parts["THREAD-ASSY"], quantity: 32, status: "released", assignee: users[:bob])
  WorkOrder.create!(part: parts["IMPLANT-V1"], quantity: 1, status: "draft")
  WorkOrder.create!(part: parts["IMPLANT-V1"], quantity: 2, status: "in_progress", assignee: users[:bob]) # will be short on ASICs/thread assys!
end

puts "Done. Log in as ada@lab.test / bob@lab.test / admin@lab.test, password: password"
