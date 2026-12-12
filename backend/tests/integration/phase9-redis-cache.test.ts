import { beforeAll, describe, expect, it } from 'vitest';
import { redisCache } from '../../src/config/redis';

describe('Phase 9: Redis Cache & Graceful Fallback', () => {
  beforeAll(async () => {
    await redisCache.invalidateAllAccounting();
  });

  it('gracefully handles cache get/set/invalidate when Redis is unconfigured or unavailable', async () => {
    await redisCache.setJson('projects:test', [{ id: 1 }], 30);
    const val = await redisCache.getJson<Array<{ id: number }>>('projects:test');
    // Either null (when REDIS_URL is unset) or cached value (when Redis is running)
    expect(val === null || (Array.isArray(val) && val[0]?.id === 1)).toBe(true);
    await redisCache.invalidatePrefix('projects:');
  });
});
