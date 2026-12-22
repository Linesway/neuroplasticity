# Electrode geometry is fixed per subject; impedance is re-measured every session;
# trials are the behavioural task the subject performed during a session.
class CreateElectrodesAndTrials < ActiveRecord::Migration[8.1]
  def change
    create_table :electrodes do |t|
      t.references :subject, null: false, foreign_key: true
      t.integer :channel, null: false
      t.string :array_name, null: false
      t.integer :row, null: false
      t.integer :col, null: false
      t.string :bank
      t.integer :pin
      t.string :location
      t.timestamps
      t.index %i[subject_id channel], unique: true
    end

    create_table :impedance_measurements do |t|
      t.references :electrode, null: false, foreign_key: true
      t.references :experiment, null: false, foreign_key: true
      t.float :ohms, null: false
      t.index %i[experiment_id electrode_id], unique: true
      t.check_constraint "ohms >= 0", name: "impedance_non_negative"
    end

    create_table :trials do |t|
      t.references :experiment, null: false, foreign_key: true
      t.integer :number, null: false
      t.integer :run_id
      t.float :start_s, null: false
      t.float :stop_s, null: false
      t.float :index_target
      t.float :mrs_target
      t.string :target_style
      t.integer :timeout_ms
      t.index %i[experiment_id number], unique: true
      t.check_constraint "stop_s >= start_s", name: "trials_ordered_times"
    end
  end
end
