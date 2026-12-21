import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// Deployed under https://linuxtro.pages.dev/labs/ by default.
export default defineConfig({
  base: process.env.VITE_BASE ?? "/labs/",
  plugins: [react()],
  server: {
    fs: {
      // Allow importing shared ../design/tokens.css
      allow: [".."],
    },
  },
});
