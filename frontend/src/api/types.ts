// Types mirror the JSON the Rails controllers render. When you change a
// serializer in backend/app/controllers, change the type here too. (TODO: generate
// these from an OpenAPI spec so they can't drift.)

export type Role = "scientist" | "engineer" | "admin";

export interface User {
  id: number;
  name: string;
  email: string;
  role: Role;
}

export type ExperimentStatus = "planned" | "running" | "completed" | "aborted";

export interface Experiment {
  id: number;
  title: string;
  notes: string | null;
  status: ExperimentStatus;
  created_at: string;
  performed_on: string | null;
  task: string | null;
  source_url: string | null;
  external_id: string | null;
  subject: { id: number; name: string; species: string };
  owner: { id: number; name: string };
}

export type Species = "pig" | "sheep" | "macaque" | "human";

export interface Subject {
  id: number;
  name: string;
  species: Species;
  sex: "M" | "F" | "U" | null;
  born_on: string | null;
  implanted_on: string | null;
  notes: string | null;
  external_id: string | null;
}

export interface SubjectListItem extends Subject {
  experiment_count: number;
  electrode_count: number;
  first_session: string | null;
  last_session: string | null;
}

export interface ElectrodeSite {
  id: number;
  channel: number;
  array_name: string;
  row: number;
  col: number;
  location: string | null;
  impedance_ohm: number | null;
  spike_rate_hz: number | null;
  rate_from_experiment_id: number | null;
}

export interface SubjectDetail extends Subject {
  experiment_count: number;
  electrodes: ElectrodeSite[];
  permissions: { update: boolean };
}

export interface Trial {
  number: number;
  run_id: number | null;
  start_s: number;
  stop_s: number;
  duration_s: number;
  index_target: number | null;
  mrs_target: number | null;
  target_style: string | null;
  timeout_ms: number | null;
}

export interface Paginated<T> {
  data: T[];
  meta: { page: number; per_page: number; total: number };
}

/** Broadband recordings have noise_sigma; spike fields exist for broadband and threshold crossings. */
export interface ChannelStats {
  channel: number;
  mean: number;
  rms: number;
  min: number | null;
  max: number | null;
  dead?: boolean;
  noise_sigma?: number;
  spike_count?: number;
  spike_rate_hz?: number;
}

export type RecordingKind = "broadband" | "threshold_crossings" | "spiking_band_power" | "kinematics";

export type RecordingStatus = "pending" | "processing" | "ready" | "failed";

export interface Recording {
  id: number;
  experiment_id: number;
  kind: RecordingKind;
  units: string;
  scale: number;
  channel_names: string[];
  channel_count: number;
  sample_rate_hz: number;
  status: RecordingStatus;
  duration_s: number | null;
  stats: ChannelStats[];
  error: string | null;
  created_at: string;
}

export interface ExperimentDetail extends Experiment {
  recordings: Recording[];
  trial_summary: { count: number; median_s: number | null };
  permissions: { update: boolean; upload: boolean };
}

/** [min, max] of one horizontal pixel-bucket of samples. */
export type Bucket = [number, number];

export interface SignalWindow {
  recording_id: number;
  channel: number;
  channel_name: string;
  units: string;
  start_s: number;
  end_s: number;
  sample_rate_hz: number;
  sample_count: number;
  buckets: Bucket[];
}

export interface TelemetrySeries {
  device_id: string;
  metric: string;
}

export interface TelemetryBucket {
  bucket: string;
  avg: number;
  min: number;
  max: number;
  count: number;
}

export interface Part {
  id: number;
  sku: string;
  name: string;
  quantity_on_hand: number;
  components: { part_id: number; sku: string; quantity: number }[];
}

export interface Requirements {
  part: { id: number; sku: string; name: string };
  quantity: number;
  requirements: { part_id: number; sku: string; name: string; needed: number; on_hand: number; short: number }[];
}

export type WorkOrderStatus = "draft" | "released" | "in_progress" | "completed" | "cancelled";

export interface WorkOrder {
  id: number;
  quantity: number;
  status: WorkOrderStatus;
  completed_at: string | null;
  allowed_transitions: WorkOrderStatus[];
  part: { id: number; sku: string; name: string };
  assignee: { id: number; name: string } | null;
}

export interface AuditEvent {
  id: number;
  action: string;
  target_type: string;
  target_id: number;
  data: Record<string, unknown>;
  created_at: string;
  actor: { id: number; name: string } | null;
}

export interface ActivityPage {
  data: AuditEvent[];
  next_cursor: number | null;
}

/** Error body shape every Rails endpoint uses (see ApplicationController#render_error). */
export interface ApiErrorBody {
  error: string;
  message: string;
  details?: unknown;
}

export interface SearchHit {
  type: "subject" | "experiment" | "recording" | "part" | "work_order";
  id: number;
  title: string;
  subtitle: string;
  path: string;
}

export interface SearchResponse {
  query: string;
  results: SearchHit[];
  took_ms: number;
}

export interface Overview {
  subjects: number;
  experiments: number;
  sessions_with_neural_data: number;
  recordings: number;
  recordings_by_status: Record<string, number>;
  recordings_by_kind: Record<string, number>;
  recorded_hours: number;
  trials: number;
  electrodes: number;
  impedance_measurements: number;
  first_session: string | null;
  last_session: string | null;
}

export interface StabilityRow {
  experiment_id: number;
  date: string;
  channels: number;
  active_channels: number;
  median_rate_hz: number;
  mean_rate_hz: number;
  median_sbp_uv: number | null;
  median_impedance_kohm: number | null;
}

export interface BehaviorRow {
  experiment_id: number;
  date: string;
  trials: number;
  timed_out: number;
  median_trial_s: number;
  p90_trial_s: number;
}

export type HeatmapMetric = "spike_rate_hz" | "sbp_uv" | "impedance_kohm";

export interface Heatmap {
  subject: { id: number; name: string } | null;
  metric: HeatmapMetric;
  units: string;
  channels: number;
  sessions: { experiment_id: number; date: string }[];
  values: (number | null)[][];
}
