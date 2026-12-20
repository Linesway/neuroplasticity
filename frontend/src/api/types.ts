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
  subject: { id: number; name: string; species: string };
  owner: { id: number; name: string };
}

export interface Paginated<T> {
  data: T[];
  meta: { page: number; per_page: number; total: number };
}

export interface ChannelStats {
  channel: number;
  mean: number;
  rms: number;
  min: number | null;
  max: number | null;
  noise_sigma: number;
  spike_count: number;
  spike_rate_hz: number;
}

export type RecordingStatus = "pending" | "processing" | "ready" | "failed";

export interface Recording {
  id: number;
  experiment_id: number;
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
}

/** [min, max] of one horizontal pixel-bucket of samples. */
export type Bucket = [number, number];

export interface SignalWindow {
  recording_id: number;
  channel: number;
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
