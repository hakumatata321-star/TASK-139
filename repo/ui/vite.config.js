import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  test: {
    environment: 'jsdom',
    globals: true,
    setupFiles: [],
    globalSetup: './vitest.globalSetup.js',
    testTimeout: 15000,
    env: {
      VITE_API_URL: 'http://localhost:3099',
    },
  },
});
