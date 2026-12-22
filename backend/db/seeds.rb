# Dev data: real neural sessions (if imported) + demo telemetry and ERP. Run with:
#   docker compose -f infra/docker-compose.yml exec backend bin/rails db:seed
# Idempotent: safe to run twice. Never runs in test (db:prepare seeds new databases).
return if Rails.env.test?

puts "Seeding..."

users = {
  ada: User.find_or_create_by!(email: "ada@lab.test") { |u| u.assign_attributes(name: "Ada (scientist)", role: "scientist", password: "password") },
  bob: User.find_or_create_by!(email: "bob@lab.test") { |u| u.assign_attributes(name: "Bob (engineer)", role: "engineer", password: "password") },
  root: User.find_or_create_by!(email: "admin@lab.test") { |u| u.assign_attributes(name: "Admin", role: "admin", password: "password") }
}

# ---- Neural data: real sessions from DANDI 001201 (LINK) -------------------
# Bundles are made by tools/link_import and mounted at /data/link (see data/README.md).
link_dir = ENV.fetch("LINK_DIR", "/data/link")
if Dir.exist?(link_dir) && Dir.children(link_dir).any?
  puts "  importing LINK sessions from #{link_dir}"
  Datasets::LinkImporter.new(link_dir, log: $stdout).call
else
  puts "  no LINK bundles in #{link_dir}: skipping neural data (see data/README.md)"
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
