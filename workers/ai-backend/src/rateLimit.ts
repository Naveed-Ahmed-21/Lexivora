import { BackendError } from './types.ts';

export interface RateLimiter {
  assertAllowed(key: string): void;
}

/**
 * Zero-cost, per-isolate sliding-window rate limiter suitable for the
 * Cloudflare Workers free tier.
 *
 * NOTE: Cloudflare Workers isolates are ephemeral and distributed across edge
 * locations, so this limits rapid abuse within an isolate but is not a global
 * billing firewall. Add a global quota store before funding live AI calls.
 */
export class InMemoryRateLimiter implements RateLimiter {
  private readonly maxRequests: number;
  private readonly windowMs: number;
  private readonly nowMs: () => number;
  private readonly buckets = new Map<string, number[]>();

  constructor(options: {
    maxRequests: number;
    windowSeconds: number;
    nowMs?: () => number;
  }) {
    this.maxRequests = Math.max(1, options.maxRequests);
    this.windowMs = Math.max(1000, options.windowSeconds * 1000);
    this.nowMs = options.nowMs ?? Date.now;
  }

  assertAllowed(key: string): void {
    const now = this.nowMs();
    const cutoff = now - this.windowMs;
    const recent = (this.buckets.get(key) ?? []).filter((timestamp) => timestamp > cutoff);

    if (recent.length >= this.maxRequests) {
      throw new BackendError(
        'RATE_LIMITED',
        'Too many requests. Please wait a moment and try again.',
        429,
      );
    }

    recent.push(now);
    this.buckets.set(key, recent);

    // Keep isolate memory bounded.
    if (this.buckets.size > 1000) {
      for (const [entryKey, timestamps] of this.buckets.entries()) {
        if (timestamps.every((ts) => ts <= cutoff)) {
          this.buckets.delete(entryKey);
        }
      }
    }
  }
}

