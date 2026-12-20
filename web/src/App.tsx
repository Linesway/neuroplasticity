import { useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { NavLink, Navigate, Route, Routes } from "react-router-dom";
import { ApiError, api, tokenStore } from "./api/client";
import type { User } from "./api/types";
import { Login } from "./pages/Login";
import { Experiments } from "./pages/Experiments";
import { ExperimentDetailPage } from "./pages/ExperimentDetail";
import { Telemetry } from "./pages/Telemetry";
import { WorkOrders } from "./pages/WorkOrders";
import { Parts } from "./pages/Parts";
import { Activity } from "./pages/Activity";

export function App() {
  const qc = useQueryClient();
  // Token lives in React state (so login re-renders) and in localStorage (so reload keeps you logged in).
  const [token, setToken] = useState(tokenStore.get());
  const me = useQuery({
    queryKey: ["me", token],
    queryFn: () => api.get<User>("/me"),
    enabled: !!token,
    retry: false,
  });

  if (!token || (me.error instanceof ApiError && me.error.status === 401)) {
    return <Login onLogin={() => setToken(tokenStore.get())} />;
  }
  if (!me.data) return <p className="pad">Loading…</p>;

  return (
    <div className="shell">
      <nav>
        <span className="brand">Cortex</span>
        <NavLink to="/experiments">Experiments</NavLink>
        <NavLink to="/telemetry">Telemetry</NavLink>
        <NavLink to="/work-orders">Work orders</NavLink>
        <NavLink to="/parts">Parts &amp; BOM</NavLink>
        <NavLink to="/activity">Activity</NavLink>
        <span className="spacer" />
        <span className="muted">
          {me.data.name} · {me.data.role}
        </span>
        <button
          className="link"
          onClick={() => {
            tokenStore.clear();
            qc.clear();
            window.location.reload();
          }}
        >
          Log out
        </button>
      </nav>
      <main>
        <Routes>
          <Route path="/" element={<Navigate to="/experiments" replace />} />
          <Route path="/experiments" element={<Experiments />} />
          <Route path="/experiments/:id" element={<ExperimentDetailPage />} />
          <Route path="/telemetry" element={<Telemetry />} />
          <Route path="/work-orders" element={<WorkOrders me={me.data} />} />
          <Route path="/parts" element={<Parts />} />
          <Route path="/activity" element={<Activity />} />
        </Routes>
      </main>
    </div>
  );
}
