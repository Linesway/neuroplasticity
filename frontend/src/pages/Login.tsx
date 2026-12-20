import { useState } from "react";
import { ApiError, request, tokenStore } from "../api/client";
import type { User } from "../api/types";

export function Login({ onLogin }: { onLogin: () => void }) {
  const [email, setEmail] = useState("ada@lab.test");
  const [password, setPassword] = useState("password");
  const [error, setError] = useState<string | null>(null);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    try {
      const res = await request<{ token: string; user: User }>("POST", "/login", { body: { email, password }, token: null });
      tokenStore.set(res.token);
      onLogin();
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "Network error: is the API running?");
    }
  }

  return (
    <form className="login card" onSubmit={submit}>
      <h1>Cortex</h1>
      <p className="muted">Seed users: ada@ (scientist), bob@ (engineer), admin@ - all @lab.test, password "password"</p>
      <label>
        Email <input value={email} onChange={(e) => setEmail(e.target.value)} autoFocus />
      </label>
      <label>
        Password <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} />
      </label>
      {error && <p className="error">{error}</p>}
      <button type="submit">Log in</button>
    </form>
  );
}
