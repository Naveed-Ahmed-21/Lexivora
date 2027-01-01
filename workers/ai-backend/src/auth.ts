import { BackendError, type VerifiedAuthUser } from './types.ts';

const GOOGLE_JWKS_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';

export interface FirebaseJwk extends JsonWebKey {
  kid?: string;
}

export interface TokenVerifier {
  verifyBearerToken(authHeader: string | null): Promise<VerifiedAuthUser>;
}

function base64UrlToUint8Array(segment: string): Uint8Array {
  const normalized = segment.replace(/-/g, '+').replace(/_/g, '/');
  const padded = normalized + '='.repeat((4 - (normalized.length % 4)) % 4);
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function decodeJsonSegment(segment: string): Record<string, unknown> {
  try {
    const bytes = base64UrlToUint8Array(segment);
    const json = new TextDecoder().decode(bytes);
    const parsed = JSON.parse(json);
    if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
      throw new Error('Not an object');
    }
    return parsed as Record<string, unknown>;
  } catch {
    throw new BackendError('UNAUTHORIZED', 'Invalid authentication token format.', 401);
  }
}

/**
 * Verifies Firebase Auth ID tokens (RS256) using Google's public JWKS and the
 * Web Crypto API (zero paid services, works natively in Cloudflare Workers).
 */
export class FirebaseJwtVerifier implements TokenVerifier {
  private readonly projectId: string;
  private readonly fetchJwks: () => Promise<FirebaseJwk[]>;
  private readonly nowSeconds: () => number;
  private cachedKeys: FirebaseJwk[] = [];
  private cacheExpiresAt = 0;

  constructor(options: {
    projectId: string;
    fetchJwks?: () => Promise<FirebaseJwk[]>;
    nowSeconds?: () => number;
  }) {
    this.projectId = options.projectId.trim();
    this.fetchJwks = options.fetchJwks ?? FirebaseJwtVerifier.defaultFetchJwks;
    this.nowSeconds = options.nowSeconds ?? (() => Math.floor(Date.now() / 1000));
  }

  static async defaultFetchJwks(): Promise<FirebaseJwk[]> {
    const response = await fetch(GOOGLE_JWKS_URL);
    if (!response.ok) {
      throw new BackendError('UNAUTHORIZED', 'Could not verify token signing keys.', 401);
    }
    const payload = (await response.json()) as { keys?: FirebaseJwk[] };
    if (!Array.isArray(payload.keys)) {
      throw new BackendError('UNAUTHORIZED', 'Invalid token signing key response.', 401);
    }
    return payload.keys;
  }

  async verifyBearerToken(authHeader: string | null): Promise<VerifiedAuthUser> {
    if (!this.projectId) {
      throw new BackendError(
        'UNAUTHORIZED',
        'Firebase project ID is not configured on the backend.',
        401,
      );
    }

    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      throw new BackendError('UNAUTHORIZED', 'Missing Bearer authentication token.', 401);
    }

    const token = authHeader.slice('Bearer '.length).trim();
    const parts = token.split('.');
    if (parts.length !== 3) {
      throw new BackendError('UNAUTHORIZED', 'Malformed authentication token.', 401);
    }

    const [encodedHeader, encodedPayload, encodedSignature] = parts;
    const header = decodeJsonSegment(encodedHeader);
    const payload = decodeJsonSegment(encodedPayload);

    if (header['alg'] !== 'RS256' || typeof header['kid'] !== 'string' || !header['kid']) {
      throw new BackendError('UNAUTHORIZED', 'Unsupported authentication token algorithm.', 401);
    }

    const jwk = await this.getKeyByKid(header['kid']);
    if (!jwk) {
      throw new BackendError('UNAUTHORIZED', 'Unknown token signing key.', 401);
    }

    const signingInput = new TextEncoder().encode(`${encodedHeader}.${encodedPayload}`);
    const signature = base64UrlToUint8Array(encodedSignature);
    const signatureBuffer = new ArrayBuffer(signature.byteLength);
    new Uint8Array(signatureBuffer).set(signature);

    const cryptoKey = await crypto.subtle.importKey(
      'jwk',
      jwk,
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
      false,
      ['verify'],
    );
    const valid = await crypto.subtle.verify(
      'RSASSA-PKCS1-v1_5',
      cryptoKey,
      signatureBuffer,
      signingInput,
    );
    if (!valid) {
      throw new BackendError('UNAUTHORIZED', 'Authentication token signature is invalid.', 401);
    }

    const now = this.nowSeconds();
    const expectedIssuer = `https://securetoken.google.com/${this.projectId}`;
    const aud = payload['aud'];
    const iss = payload['iss'];
    const sub = payload['sub'];
    const exp = payload['exp'];
    const iat = payload['iat'];

    if (aud !== this.projectId || iss !== expectedIssuer) {
      throw new BackendError('UNAUTHORIZED', 'Authentication token audience or issuer mismatch.', 401);
    }
    if (typeof sub !== 'string' || sub.trim().length === 0 || sub.length > 128) {
      throw new BackendError('UNAUTHORIZED', 'Authentication token missing valid user ID.', 401);
    }
    if (typeof exp !== 'number' || exp <= now) {
      throw new BackendError('UNAUTHORIZED', 'Authentication token has expired.', 401);
    }
    if (typeof iat !== 'number' || iat > now + 60) {
      throw new BackendError('UNAUTHORIZED', 'Authentication token issue time is invalid.', 401);
    }

    return {
      uid: sub.trim(),
      email: typeof payload['email'] === 'string' ? payload['email'] : undefined,
      emailVerified: payload['email_verified'] === true,
    };
  }

  private async getKeyByKid(kid: string): Promise<FirebaseJwk | undefined> {
    const now = this.nowSeconds();
    if (this.cachedKeys.length === 0 || now >= this.cacheExpiresAt) {
      this.cachedKeys = await this.fetchJwks();
      this.cacheExpiresAt = now + 3600;
    }
    return this.cachedKeys.find((key) => key.kid === kid);
  }
}

