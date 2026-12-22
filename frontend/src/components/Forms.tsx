import { useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { ApiError, api } from "../api/client";
import type { Experiment, ExperimentStatus, Subject, SubjectListItem } from "../api/types";

/** Rails 422s carry { details: { field: ["msg"] } }; show them next to the form. */
function ErrorList({ error }: { error: unknown }) {
  if (!error) return null;
  const details = error instanceof ApiError ? (error.body.details as Record<string, string[]> | undefined) : undefined;
  return (
    <div className="error">
      {error instanceof Error ? error.message : String(error)}
      {details && typeof details === "object" && (
        <ul>
          {Object.entries(details).map(([field, msgs]) => (
            <li key={field}>{Array.isArray(msgs) ? msgs.join(", ") : String(msgs)}</li>
          ))}
        </ul>
      )}
    </div>
  );
}

// Local date, not UTC: in the evening the UTC date is already tomorrow.
const today = () => new Date(Date.now() - new Date().getTimezoneOffset() * 60_000).toISOString().slice(0, 10);

export function ExperimentForm({ initial, onDone }: { initial?: Experiment; onDone: (e: Experiment) => void }) {
  const qc = useQueryClient();
  const subjects = useQuery({ queryKey: ["subjects"], queryFn: () => api.get<SubjectListItem[]>("/subjects") });
  const [form, setForm] = useState({
    title: initial?.title ?? "",
    subject_id: initial?.subject.id ?? 0,
    status: initial?.status ?? ("planned" as ExperimentStatus),
    performed_on: initial?.performed_on ?? today(),
    task: initial?.task ?? "",
    notes: initial?.notes ?? "",
  });
  const subjectId = form.subject_id || subjects.data?.[0]?.id || 0;
  const save = useMutation({
    mutationFn: () => {
      const body = { experiment: { ...form, subject_id: subjectId } };
      return initial ? api.patch<Experiment>(`/experiments/${initial.id}`, body) : api.post<Experiment>("/experiments", body);
    },
    onSuccess: (e) => {
      qc.invalidateQueries({ queryKey: ["experiments"] });
      qc.invalidateQueries({ queryKey: ["experiment"] });
      onDone(e);
    },
  });
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });

  return (
    <form
      className="card form"
      onSubmit={(e) => {
        e.preventDefault();
        save.mutate();
      }}
    >
      <h3>{initial ? "Edit experiment" : "New experiment"}</h3>
      <label>
        Title <input required value={form.title} onChange={set("title")} placeholder="e.g. Impedance check after explant" />
      </label>
      <div className="row">
        <label>
          Subject
          <select value={subjectId} onChange={(e) => setForm({ ...form, subject_id: +e.target.value })}>
            {subjects.data?.map((s) => (
              <option key={s.id} value={s.id}>
                {s.name} ({s.species})
              </option>
            ))}
          </select>
        </label>
        <label>
          Status
          <select value={form.status} onChange={set("status")}>
            {["planned", "running", "completed", "aborted"].map((s) => (
              <option key={s}>{s}</option>
            ))}
          </select>
        </label>
        <label>
          Date <input type="date" value={form.performed_on} onChange={set("performed_on")} />
        </label>
        <label>
          Task <input value={form.task} onChange={set("task")} placeholder="Center-out" />
        </label>
      </div>
      <label>
        Notes <textarea rows={3} value={form.notes} onChange={set("notes")} />
      </label>
      <ErrorList error={save.error} />
      <div className="actions">
        <button type="submit" className="primary" disabled={save.isPending}>
          {save.isPending ? "Saving…" : initial ? "Save changes" : "Create experiment"}
        </button>
      </div>
    </form>
  );
}

export function SubjectForm({ initial, onDone }: { initial?: Subject; onDone: (s: Subject) => void }) {
  const qc = useQueryClient();
  const [form, setForm] = useState({
    name: initial?.name ?? "",
    species: initial?.species ?? "macaque",
    sex: initial?.sex ?? "",
    born_on: initial?.born_on ?? "",
    implanted_on: initial?.implanted_on ?? "",
    notes: initial?.notes ?? "",
  });
  const save = useMutation({
    mutationFn: () => {
      const body = { subject: { ...form, sex: form.sex || null, born_on: form.born_on || null, implanted_on: form.implanted_on || null } };
      return initial ? api.patch<Subject>(`/subjects/${initial.id}`, body) : api.post<Subject>("/subjects", body);
    },
    onSuccess: (s) => {
      qc.invalidateQueries({ queryKey: ["subjects"] });
      qc.invalidateQueries({ queryKey: ["subject"] });
      onDone(s);
    },
  });
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });

  return (
    <form
      className="card form"
      onSubmit={(e) => {
        e.preventDefault();
        save.mutate();
      }}
    >
      <h3>{initial ? "Edit subject" : "New subject"}</h3>
      <div className="row">
        <label>
          Name <input required value={form.name} onChange={set("name")} />
        </label>
        <label>
          Species
          <select value={form.species} onChange={set("species")}>
            {["macaque", "pig", "sheep", "human"].map((s) => (
              <option key={s}>{s}</option>
            ))}
          </select>
        </label>
        <label>
          Sex
          <select value={form.sex} onChange={set("sex")}>
            <option value="">–</option>
            <option value="M">M</option>
            <option value="F">F</option>
            <option value="U">Unknown</option>
          </select>
        </label>
        <label>
          Born <input type="date" value={form.born_on} onChange={set("born_on")} />
        </label>
        <label>
          Implanted <input type="date" value={form.implanted_on} onChange={set("implanted_on")} />
        </label>
      </div>
      <label>
        Notes <textarea rows={3} value={form.notes} onChange={set("notes")} />
      </label>
      <ErrorList error={save.error} />
      <div className="actions">
        <button type="submit" className="primary" disabled={save.isPending}>
          {save.isPending ? "Saving…" : initial ? "Save changes" : "Create subject"}
        </button>
      </div>
    </form>
  );
}
