# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_01_01_000006) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "audit_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.string "target_type", null: false
    t.bigint "target_id", null: false
    t.string "action", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["actor_id"], name: "index_audit_events_on_actor_id"
    t.index ["target_type", "target_id"], name: "index_audit_events_on_target"
  end

  create_table "bom_lines", force: :cascade do |t|
    t.bigint "parent_part_id", null: false
    t.bigint "child_part_id", null: false
    t.integer "quantity", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["child_part_id"], name: "index_bom_lines_on_child_part_id"
    t.index ["parent_part_id", "child_part_id"], name: "index_bom_lines_on_parent_part_id_and_child_part_id", unique: true
    t.index ["parent_part_id"], name: "index_bom_lines_on_parent_part_id"
    t.check_constraint "parent_part_id <> child_part_id", name: "bom_lines_no_self_reference"
    t.check_constraint "quantity > 0", name: "bom_lines_positive_qty"
  end

  create_table "experiments", force: :cascade do |t|
    t.bigint "subject_id", null: false
    t.bigint "owner_id", null: false
    t.string "title", null: false
    t.text "notes"
    t.string "status", default: "planned", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_id"], name: "index_experiments_on_owner_id"
    t.index ["status"], name: "index_experiments_on_status"
    t.index ["subject_id"], name: "index_experiments_on_subject_id"
  end

  create_table "parts", force: :cascade do |t|
    t.string "sku", null: false
    t.string "name", null: false
    t.integer "quantity_on_hand", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["sku"], name: "index_parts_on_sku", unique: true
    t.check_constraint "quantity_on_hand >= 0", name: "parts_non_negative_stock"
  end

  create_table "recordings", force: :cascade do |t|
    t.bigint "experiment_id", null: false
    t.integer "channel_count", null: false
    t.integer "sample_rate_hz", null: false
    t.binary "raw_data", null: false
    t.string "status", default: "pending", null: false
    t.float "duration_s"
    t.jsonb "stats", default: [], null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["experiment_id"], name: "index_recordings_on_experiment_id"
  end

  create_table "subjects", force: :cascade do |t|
    t.string "name", null: false
    t.string "species", null: false
    t.date "implanted_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_subjects_on_name", unique: true
  end

  create_table "telemetry_readings", force: :cascade do |t|
    t.string "device_id", null: false
    t.string "metric", null: false
    t.float "value", null: false
    t.datetime "recorded_at", null: false
    t.datetime "created_at", null: false
    t.index ["device_id", "metric", "recorded_at"], name: "idx_telemetry_series", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "password_digest", null: false
    t.string "role", default: "scientist", null: false
    t.string "api_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_token"], name: "index_users_on_api_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  create_table "work_orders", force: :cascade do |t|
    t.bigint "part_id", null: false
    t.bigint "assignee_id"
    t.integer "quantity", null: false
    t.string "status", default: "draft", null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assignee_id"], name: "index_work_orders_on_assignee_id"
    t.index ["part_id"], name: "index_work_orders_on_part_id"
    t.index ["status"], name: "index_work_orders_on_status"
  end

  add_foreign_key "audit_events", "users", column: "actor_id"
  add_foreign_key "bom_lines", "parts", column: "child_part_id"
  add_foreign_key "bom_lines", "parts", column: "parent_part_id"
  add_foreign_key "experiments", "subjects"
  add_foreign_key "experiments", "users", column: "owner_id"
  add_foreign_key "recordings", "experiments"
  add_foreign_key "work_orders", "parts"
  add_foreign_key "work_orders", "users", column: "assignee_id"
end
