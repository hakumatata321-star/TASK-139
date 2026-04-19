import { spawn } from 'child_process';
import { resolve, dirname } from 'path';
import { fileURLToPath } from 'url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const serverDir = resolve(__dirname, '../server');
const tsNodeBin = resolve(serverDir, 'node_modules/.bin/ts-node');

let serverProcess;

async function waitForHealth(url, maxMs = 20000) {
  const deadline = Date.now() + maxMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(url);
      if (res.ok) return;
    } catch {
      // not up yet
    }
    await new Promise(r => setTimeout(r, 300));
  }
  throw new Error(`Test server did not become healthy at ${url} within ${maxMs}ms`);
}

export async function setup() {
  serverProcess = spawn(
    tsNodeBin,
    ['--project', 'tsconfig.json', 'src/index.ts'],
    {
      cwd: serverDir,
      env: {
        ...process.env,
        // NODE_ENV must NOT be 'test' so that app.listen() runs in index.ts
        NODE_ENV: 'development',
        DB_PATH: '/tmp/meridianops_ui_test.db',
        PORT: '3099',
        JWT_SECRET: 'meridianops-test-only-secret-not-for-production',
        ADMIN_INITIAL_PASSWORD: 'Admin@12345!',
      },
      stdio: ['ignore', 'pipe', 'pipe'],
    }
  );

  serverProcess.stdout?.on('data', d => process.stdout.write('[server] ' + d));
  serverProcess.stderr?.on('data', d => process.stderr.write('[server] ' + d));
  serverProcess.on('error', err => { throw new Error('Failed to start test server: ' + err.message); });

  await waitForHealth('http://localhost:3099/health');
}

export async function teardown() {
  if (serverProcess) {
    serverProcess.kill('SIGTERM');
    await new Promise(r => setTimeout(r, 500));
  }
}
