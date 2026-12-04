import { Hono } from 'hono';
import { WorkerMailer } from 'worker-mailer';
import { Env, JwtUser } from './types';
import { hashPassword, signJwt, verifyJwt, verifyPassword } from './crypto';

export const authRoutes = new Hono<{ Bindings: Env }>();

function checkAdmin(uid: string, email: string, env: Env): boolean {
  return (
    uid === env.ADMIN_UID ||
    email.trim().toLowerCase() === env.ADMIN_EMAIL.trim().toLowerCase()
  );
}

async function sendOtpEmail(env: Env, toEmail: string, otp: string, purpose: string): Promise<void> {
  const mailer = await WorkerMailer.connect({
    host: env.SMTP_HOST.trim(),
    port: Number(env.SMTP_PORT || '465'),
    secure: Number(env.SMTP_PORT || '465') === 465,
    authType: 'plain',
    credentials: {
      username: env.SMTP_USER.trim(),
      password: env.SMTP_PASS.trim(),
    },
  });

  const subject =
    purpose === 'reset'
      ? 'CloudGuard Password Reset OTP'
      : 'CloudGuard Email Verification OTP';

  await mailer.send({
    from: {
      name: env.SMTP_FROM_NAME || 'CloudGuard Security',
      email: env.SMTP_USER.trim(),
    },
    to: [{ email: toEmail }],
    subject,
    text: `Your CloudGuard OTP is: ${otp}\n\nThis code expires in 10 minutes. Do not share it with anyone.`,
    html: `
      <div style="font-family:sans-serif;max-width:480px;margin:auto;padding:24px;border:1px solid #e5e7eb;border-radius:12px;">
        <h2 style="margin:0 0 12px;color:#111827;">CloudGuard Verification</h2>
        <p style="color:#4b5563;">Use the OTP below to continue:</p>
        <div style="font-size:32px;font-weight:bold;letter-spacing:6px;padding:16px;background:#f3f4f6;border-radius:8px;text-align:center;color:#111827;">
          ${otp}
        </div>
        <p style="color:#6b7280;font-size:13px;margin-top:16px;">This OTP is valid for 10 minutes.</p>
      </div>
    `,
  });
}

// 1. Send OTP via user's own SMTP email
authRoutes.post('/send-otp', async (c) => {
  const { email, purpose = 'register' } = await c.req.json<{ email: string; purpose?: string }>();
  const normalized = email?.trim().toLowerCase();
  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  if (!normalized || !emailRegex.test(normalized)) {
    return c.json({ error: 'Please enter a valid email address.' }, 400);
  }

  // Check duplicate email on registration BEFORE sending OTP
  if (purpose === 'register') {
    const existing = await c.env.DB.prepare('SELECT uid FROM users WHERE email = ?')
      .bind(normalized)
      .first();
    if (existing) {
      return c.json(
        { error: 'This email is already in use. Please use another email or Sign In.' },
        409
      );
    }
  } else if (purpose === 'reset') {
    const existing = await c.env.DB.prepare('SELECT uid FROM users WHERE email = ?')
      .bind(normalized)
      .first();
    if (!existing) {
      return c.json({ error: 'No account found with this email address.' }, 404);
    }
  }

  // Rate limit: 60s cooldown per email
  const cooldownKey = `otp_cooldown:${purpose}:${normalized}`;
  if (await c.env.OTP_KV.get(cooldownKey)) {
    return c.json({ error: 'Please wait 60 seconds before requesting another OTP.' }, 429);
  }

  // Cryptographically secure 6-digit OTP
  const rand = new Uint32Array(1);
  crypto.getRandomValues(rand);
  const otp = ((rand[0] % 900000) + 100000).toString();

  await c.env.OTP_KV.put(
    `otp:${purpose}:${normalized}`,
    JSON.stringify({ otp, attempts: 0 }),
    { expirationTtl: 600 }
  );
  await c.env.OTP_KV.put(cooldownKey, '1', { expirationTtl: 60 });

  try {
    await sendOtpEmail(c.env, normalized, otp, purpose);
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    return c.json({ error: `Failed to send OTP email: ${msg}` }, 500);
  }
  return c.json({ ok: true, message: 'OTP sent to email' });
});

// 2. Verify OTP
authRoutes.post('/verify-otp', async (c) => {
  const { email, otp, purpose = 'register' } = await c.req.json<{
    email: string;
    otp: string;
    purpose?: string;
  }>();
  const normalized = email?.trim().toLowerCase();
  const key = `otp:${purpose}:${normalized}`;
  const raw = await c.env.OTP_KV.get(key);
  if (!raw) return c.json({ error: 'OTP expired or not found' }, 400);

  const record = JSON.parse(raw) as { otp: string; attempts: number };
  if (record.attempts >= 5) {
    await c.env.OTP_KV.delete(key);
    return c.json({ error: 'Too many failed attempts. Request a new OTP.' }, 429);
  }

  if (record.otp !== otp?.trim()) {
    record.attempts += 1;
    await c.env.OTP_KV.put(key, JSON.stringify(record), { expirationTtl: 600 });
    return c.json({ error: 'Invalid OTP' }, 400);
  }

  // Mark as verified for 15 minutes
  await c.env.OTP_KV.delete(key);
  await c.env.OTP_KV.put(`otp_verified:${purpose}:${normalized}`, '1', { expirationTtl: 900 });
  return c.json({ ok: true, verified: true });
});

// 3. Email + Password Register (requires verified OTP)
authRoutes.post('/register', async (c) => {
  const { email, password, displayName, username, otp } = await c.req.json<{
    email: string;
    password: string;
    displayName?: string;
    username?: string;
    otp?: string;
  }>();

  const normalized = email?.trim().toLowerCase();
  if (!normalized || !password || password.length < 6) {
    return c.json({ error: 'Valid email and password (min 6 chars) required' }, 400);
  }

  // Allow either pre-verified OTP or inline OTP
  const verifiedKey = `otp_verified:register:${normalized}`;
  const isPreVerified = await c.env.OTP_KV.get(verifiedKey);
  if (!isPreVerified) {
    if (!otp) return c.json({ error: 'Email OTP verification required' }, 400);
    const raw = await c.env.OTP_KV.get(`otp:register:${normalized}`);
    if (!raw || JSON.parse(raw).otp !== otp.trim()) {
      return c.json({ error: 'Invalid or expired OTP' }, 400);
    }
    await c.env.OTP_KV.delete(`otp:register:${normalized}`);
  } else {
    await c.env.OTP_KV.delete(verifiedKey);
  }

  const existing = await c.env.DB.prepare('SELECT uid FROM users WHERE email = ?')
    .bind(normalized)
    .first();
  if (existing) return c.json({ error: 'Email already registered' }, 409);

  const uid = crypto.randomUUID();
  const passwordHash = await hashPassword(password);

  await c.env.DB.prepare(
    `INSERT INTO users (uid, email, username, display_name, password_hash, auth_provider, email_verified)
     VALUES (?, ?, ?, ?, ?, 'email', 1)`
  )
    .bind(uid, normalized, username?.trim() || null, displayName?.trim() || null, passwordHash)
    .run();

  const token = await signJwt(
    { uid, email: normalized, isAdmin: checkAdmin(uid, normalized, c.env) },
    c.env.JWT_SECRET
  );

  return c.json({
    token,
    user: { uid, email: normalized, username: username || null, displayName: displayName || null },
  });
});

// 4. Email/Username + Password Login (with brute-force protection)
authRoutes.post('/login', async (c) => {
  const { identifier, password } = await c.req.json<{ identifier: string; password: string }>();
  const id = identifier?.trim().toLowerCase();
  if (!id || !password) return c.json({ error: 'Credentials required' }, 400);

  const failKey = `login_fail:${id}`;
  const failCountRaw = await c.env.OTP_KV.get(failKey);
  const failCount = failCountRaw ? Number(failCountRaw) : 0;
  if (failCount >= 5) {
    return c.json(
      { error: 'Too many failed login attempts. Please wait 5 minutes or reset your password.' },
      429
    );
  }

  const user = await c.env.DB.prepare(
    `SELECT uid, email, username, display_name, password_hash, storage_used, storage_limit, extra_json
     FROM users WHERE email = ? COLLATE NOCASE OR username = ? COLLATE NOCASE LIMIT 1`
  )
    .bind(id, id)
    .first<{
      uid: string;
      email: string;
      username: string | null;
      display_name: string | null;
      password_hash: string | null;
      storage_used: number;
      storage_limit: number;
      extra_json: string;
    }>();

  if (!user || !user.password_hash) {
    await c.env.OTP_KV.put(failKey, String(failCount + 1), { expirationTtl: 300 });
    return c.json({ error: 'Invalid email or password' }, 401);
  }

  const ok = await verifyPassword(password, user.password_hash);
  if (!ok) {
    await c.env.OTP_KV.put(failKey, String(failCount + 1), { expirationTtl: 300 });
    return c.json({ error: 'Invalid email or password' }, 401);
  }

  if (failCount > 0) {
    await c.env.OTP_KV.delete(failKey);
  }

  const token = await signJwt(
    { uid: user.uid, email: user.email, isAdmin: checkAdmin(user.uid, user.email, c.env) },
    c.env.JWT_SECRET
  );

  return c.json({
    token,
    user: {
      uid: user.uid,
      email: user.email,
      username: user.username,
      displayName: user.display_name,
      storageUsed: user.storage_used,
      storageLimit: user.storage_limit,
      ...JSON.parse(user.extra_json || '{}'),
    },
  });
});

// 5. Google Sign-In (verifies Google ID Token from Flutter google_sign_in)
authRoutes.post('/google', async (c) => {
  const { idToken } = await c.req.json<{ idToken: string }>();
  if (!idToken) return c.json({ error: 'idToken is required' }, 400);

  const res = await fetch(`https://oauth2.googleapis.com/tokeninfo?id_token=${encodeURIComponent(idToken)}`);
  if (!res.ok) return c.json({ error: 'Invalid Google token' }, 401);

  const payload = await res.json<{
    email?: string;
    email_verified?: string;
    name?: string;
    picture?: string;
    aud?: string;
    sub?: string;
  }>();

  if (!payload.email || payload.email_verified !== 'true') {
    return c.json({ error: 'Google email not verified' }, 401);
  }
  if (c.env.GOOGLE_CLIENT_ID && payload.aud !== c.env.GOOGLE_CLIENT_ID) {
    return c.json({ error: 'Token audience mismatch' }, 401);
  }

  const normalized = payload.email.trim().toLowerCase();
  let user = await c.env.DB.prepare(
    'SELECT uid, email, username, display_name, storage_used, storage_limit, extra_json FROM users WHERE email = ?'
  )
    .bind(normalized)
    .first<{
      uid: string;
      email: string;
      username: string | null;
      display_name: string | null;
      storage_used: number;
      storage_limit: number;
      extra_json: string;
    }>();

  if (!user) {
    const uid = crypto.randomUUID();
    const extra = JSON.stringify({ photoUrl: payload.picture || null });
    await c.env.DB.prepare(
      `INSERT INTO users (uid, email, display_name, auth_provider, email_verified, extra_json)
       VALUES (?, ?, ?, 'google', 1, ?)`
    )
      .bind(uid, normalized, payload.name || null, extra)
      .run();

    user = {
      uid,
      email: normalized,
      username: null,
      display_name: payload.name || null,
      storage_used: 0,
      storage_limit: 5368709120,
      extra_json: extra,
    };
  }

  const token = await signJwt(
    { uid: user.uid, email: user.email, isAdmin: checkAdmin(user.uid, user.email, c.env) },
    c.env.JWT_SECRET
  );

  return c.json({
    token,
    user: {
      uid: user.uid,
      email: user.email,
      username: user.username,
      displayName: user.display_name,
      storageUsed: user.storage_used,
      storageLimit: user.storage_limit,
      ...JSON.parse(user.extra_json || '{}'),
    },
  });
});

// 6. Reset Password using verified OTP
authRoutes.post('/reset-password', async (c) => {
  const { email, newPassword, otp } = await c.req.json<{
    email: string;
    newPassword: string;
    otp?: string;
  }>();
  const normalized = email?.trim().toLowerCase();
  if (!normalized || !newPassword || newPassword.length < 6) {
    return c.json({ error: 'Valid email and newPassword (min 6 chars) required' }, 400);
  }

  const verifiedKey = `otp_verified:reset:${normalized}`;
  const isPreVerified = await c.env.OTP_KV.get(verifiedKey);
  if (!isPreVerified) {
    if (!otp) return c.json({ error: 'OTP verification required' }, 400);
    const raw = await c.env.OTP_KV.get(`otp:reset:${normalized}`);
    if (!raw || JSON.parse(raw).otp !== otp.trim()) {
      return c.json({ error: 'Invalid or expired OTP' }, 400);
    }
    await c.env.OTP_KV.delete(`otp:reset:${normalized}`);
  } else {
    await c.env.OTP_KV.delete(verifiedKey);
  }

  const passwordHash = await hashPassword(newPassword);
  const result = await c.env.DB.prepare(
    `UPDATE users SET password_hash = ?, updated_at = datetime('now') WHERE email = ?`
  )
    .bind(passwordHash, normalized)
    .run();

  if (!result.meta.changes) return c.json({ error: 'User not found' }, 404);
  return c.json({ ok: true, message: 'Password updated' });
});

// 7. Current User Profile
authRoutes.get('/me', async (c) => {
  const authHeader = c.req.header('Authorization') || '';
  const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : '';
  const jwtUser: JwtUser | null = token ? await verifyJwt(token, c.env.JWT_SECRET) : null;
  if (!jwtUser) return c.json({ error: 'Unauthorized' }, 401);

  const user = await c.env.DB.prepare(
    'SELECT uid, email, username, display_name, storage_used, storage_limit, extra_json FROM users WHERE uid = ?'
  )
    .bind(jwtUser.uid)
    .first<{
      uid: string;
      email: string;
      username: string | null;
      display_name: string | null;
      storage_used: number;
      storage_limit: number;
      extra_json: string;
    }>();

  if (!user) return c.json({ error: 'User not found' }, 404);
  return c.json({
    uid: user.uid,
    email: user.email,
    username: user.username,
    displayName: user.display_name,
    storageUsed: user.storage_used,
    storageLimit: user.storage_limit,
    isAdmin: jwtUser.isAdmin,
    ...JSON.parse(user.extra_json || '{}'),
  });
});
