/// <reference types="vitest/config" />
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// In dev, the browser talks only to Vite (5173); Vite forwards /api to Rails.
// Same origin => no CORS config needed. In docker compose the API host is "backend".
export default defineConfig({
  plugins: [react()],
  server: {
    proxy: { "/api": process.env.VITE_API_PROXY ?? "http://localhost:3000" },
    // Docker bind mounts on Windows/macOS don't deliver file-change events, so poll.
    watch: process.env.VITE_POLL ? { usePolling: true, interval: 300 } : undefined,
  },
  test: { environment: "node" },
});
