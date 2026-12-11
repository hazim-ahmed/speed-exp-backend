import request from 'supertest';
import { createApp } from '../../src/app';

export function buildTestAgent() {
  const app = createApp();
  return request(app);
}

export async function loginTestAdmin(
  agent: ReturnType<typeof request>,
  loginName = 'admin',
  password = 'AdminPassword123!',
): Promise<string> {
  const res = await agent.post('/api/v1/auth/login').send({ loginName, password });
  if (res.status !== 200 || !res.body?.data?.token) {
    throw new Error(`Test login failed: ${res.status} ${JSON.stringify(res.body)}`);
  }
  return res.body.data.token as string;
}
