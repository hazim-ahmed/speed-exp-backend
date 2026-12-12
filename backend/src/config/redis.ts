import Redis from 'ioredis';
import { config } from './env';
import { logger } from './logger';

class RedisCacheService {
  private client: Redis | null = null;
  private warnedUnavailable = false;

  private getClient(): Redis | null {
    if (!config.redisUrl) {
      return null;
    }
    if (!this.client) {
      this.client = new Redis(config.redisUrl, {
        lazyConnect: true,
        maxRetriesPerRequest: 1,
        enableOfflineQueue: false,
        connectTimeout: 1500,
      });
      this.client.on('error', (err) => {
        if (!this.warnedUnavailable) {
          this.warnedUnavailable = true;
          logger.warn({ err: err.message }, 'Redis unavailable; falling back to PostgreSQL');
        }
      });
    }
    return this.client;
  }

  async getJson<T>(key: string): Promise<T | null> {
    const client = this.getClient();
    if (!client) return null;
    try {
      const raw = await client.get(key);
      if (!raw) return null;
      return JSON.parse(raw) as T;
    } catch {
      return null;
    }
  }

  async setJson(key: string, value: unknown, ttlSeconds = 60): Promise<void> {
    const client = this.getClient();
    if (!client) return;
    try {
      await client.set(key, JSON.stringify(value), 'EX', ttlSeconds);
    } catch {
      // Graceful fallback
    }
  }

  async invalidatePrefix(prefix: string): Promise<void> {
    const client = this.getClient();
    if (!client) return;
    try {
      let cursor = '0';
      do {
        const [nextCursor, keys] = await client.scan(cursor, 'MATCH', `${prefix}*`, 'COUNT', 100);
        cursor = nextCursor;
        if (keys.length > 0) {
          await client.del(...keys);
        }
      } while (cursor !== '0');
    } catch {
      // Graceful fallback
    }
  }

  async invalidateAllAccounting(): Promise<void> {
    await Promise.all([
      this.invalidatePrefix('projects:'),
      this.invalidatePrefix('expense_categories:'),
      this.invalidatePrefix('contractors:'),
      this.invalidatePrefix('reports:'),
      this.invalidatePrefix('journals:'),
    ]);
  }

  async close(): Promise<void> {
    if (this.client) {
      await this.client.quit().catch(() => undefined);
      this.client = null;
    }
  }
}

export const redisCache = new RedisCacheService();
