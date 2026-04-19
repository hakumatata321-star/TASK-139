process.env.NODE_ENV = 'test';
process.env.DB_PATH = '/tmp/meridianops-test-' + Date.now() + '.db';

import request from 'supertest';
import app from '../src/index';
import { closeDb } from '../src/database';

describe('Health Check', () => {
  afterAll(() => {
    closeDb();
  });

  it('GET /health returns 200 with status ok', async () => {
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
    expect(res.body.service).toBe('meridianops-server');
  });
});
