import { Hono } from 'hono';
import { Env, JwtUser } from './types';
import { hashPassword, verifyPassword } from './crypto';

const USER_TABLES = new Set([
  'categories',
  'files',
  'passwords',
  'contacts',
  'notes',
  'reminders',
  'important_dates',
  'notifications',
  'payments',
]);

const GLOBAL_TABLES = new Set([
  'settings',
  'announcements',
  'coupons',
  'storage_plans',
  'broadcast_history',
  'song_requests',
]);

export const crudRoutes = new Hono<{ Bindings: Env; Variables: { user: JwtUser } }>();

// ─── User-Owned Subcollections ───────────────────────────────────────────────

crudRoutes.get('/data/:table', async (c) => {
  const table = c.req.param('table');
  if (!USER_TABLES.has(table)) return c.json({ error: 'Invalid collection' }, 400);

  const user = c.get('user');
  const targetUid = c.req.query('userId') || user.uid;
  if (targetUid !== user.uid && !user.isAdmin) {
    return c.json({ error: 'Forbidden' }, 403);
  }

  let sql = `SELECT id, data, created_at, updated_at FROM ${table} WHERE user_id = ?`;
  const params: unknown[] = [targetUid];

  if (table === 'files') {
    const categoryId = c.req.query('categoryId');
    const isTrashed = c.req.query('isTrashed');
    const isHidden = c.req.query('isHidden');
    if (categoryId !== undefined) {
      sql += ' AND category_id = ?';
      params.push(categoryId);
    }
    if (isTrashed !== undefined) {
      sql += ' AND is_trashed = ?';
      params.push(isTrashed === 'true' || isTrashed === '1' ? 1 : 0);
    }
    if (isHidden !== undefined) {
      sql += ' AND is_hidden = ?';
      params.push(isHidden === 'true' || isHidden === '1' ? 1 : 0);
    }
  }

  sql += ' ORDER BY created_at DESC';
  const rows = await c.env.DB.prepare(sql).bind(...params).all<{
    id: string;
    data: string;
    created_at: string;
    updated_at: string;
  }>();

  const items = rows.results.map((r) => ({
    id: r.id,
    ...JSON.parse(r.data),
  }));
  return c.json({ items });
});

crudRoutes.post('/data/:table', async (c) => {
  const table = c.req.param('table');
  if (!USER_TABLES.has(table)) return c.json({ error: 'Invalid collection' }, 400);

  const user = c.get('user');
  const body = await c.req.json<Record<string, unknown>>();
  const id = (typeof body.id === 'string' && body.id.length > 0 ? body.id : undefined) || crypto.randomUUID();
  const payload = { ...body, id };
  const json = JSON.stringify(payload);

  if (table === 'files') {
    await c.env.DB.prepare(
      `INSERT OR REPLACE INTO files (id, user_id, category_id, is_trashed, is_hidden, data, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, datetime('now'))`
    )
      .bind(
        id,
        user.uid,
        typeof body.categoryId === 'string' ? body.categoryId : null,
        body.isTrashed ? 1 : 0,
        body.isHidden ? 1 : 0,
        json
      )
      .run();
  } else {
    await c.env.DB.prepare(
      `INSERT OR REPLACE INTO ${table} (id, user_id, data, updated_at)
       VALUES (?, ?, ?, datetime('now'))`
    )
      .bind(id, user.uid, json)
      .run();
  }

  return c.json({ id, item: payload }, 201);
});

crudRoutes.put('/data/:table/:id', async (c) => {
  const table = c.req.param('table');
  const id = c.req.param('id');
  if (!USER_TABLES.has(table)) return c.json({ error: 'Invalid collection' }, 400);

  const user = c.get('user');
  const existing = await c.env.DB.prepare(`SELECT data FROM ${table} WHERE user_id = ? AND id = ?`)
    .bind(user.uid, id)
    .first<{ data: string }>();

  const updates = await c.req.json<Record<string, unknown>>();
  const merged = { ...(existing ? JSON.parse(existing.data) : {}), ...updates, id };
  const json = JSON.stringify(merged);

  if (table === 'files') {
    await c.env.DB.prepare(
      `INSERT OR REPLACE INTO files (id, user_id, category_id, is_trashed, is_hidden, data, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, datetime('now'))`
    )
      .bind(
        id,
        user.uid,
        typeof merged.categoryId === 'string' ? merged.categoryId : null,
        merged.isTrashed ? 1 : 0,
        merged.isHidden ? 1 : 0,
        json
      )
      .run();
  } else {
    await c.env.DB.prepare(
      `INSERT OR REPLACE INTO ${table} (id, user_id, data, updated_at)
       VALUES (?, ?, ?, datetime('now'))`
    )
      .bind(id, user.uid, json)
      .run();
  }

  return c.json({ id, item: merged });
});

crudRoutes.delete('/data/:table/:id', async (c) => {
  const table = c.req.param('table');
  const id = c.req.param('id');
  if (!USER_TABLES.has(table)) return c.json({ error: 'Invalid collection' }, 400);

  const user = c.get('user');
  await c.env.DB.prepare(`DELETE FROM ${table} WHERE user_id = ? AND id = ?`)
    .bind(user.uid, id)
    .run();
  return c.json({ ok: true, id });
});

// ─── User Profile Update ─────────────────────────────────────────────────────

crudRoutes.patch('/user/profile', async (c) => {
  const user = c.get('user');
  const updates = await c.req.json<Record<string, unknown>>();

  const current = await c.env.DB.prepare(
    'SELECT display_name, username, storage_used, storage_limit, extra_json FROM users WHERE uid = ?'
  )
    .bind(user.uid)
    .first<{
      display_name: string | null;
      username: string | null;
      storage_used: number;
      storage_limit: number;
      extra_json: string;
    }>();

  if (!current) return c.json({ error: 'User not found' }, 404);

  const extra = { ...JSON.parse(current.extra_json || '{}'), ...updates };
  delete extra.displayName;
  delete extra.username;
  delete extra.storageUsed;
  delete extra.storageLimit;

  await c.env.DB.prepare(
    `UPDATE users SET
      display_name = COALESCE(?, display_name),
      username = COALESCE(?, username),
      storage_used = COALESCE(?, storage_used),
      storage_limit = COALESCE(?, storage_limit),
      extra_json = ?,
      updated_at = datetime('now')
     WHERE uid = ?`
  )
    .bind(
      typeof updates.displayName === 'string' ? updates.displayName : null,
      typeof updates.username === 'string' ? updates.username : null,
      typeof updates.storageUsed === 'number' ? updates.storageUsed : null,
      typeof updates.storageLimit === 'number' ? updates.storageLimit : null,
      JSON.stringify(extra),
      user.uid
    )
    .run();

  return c.json({ ok: true });
});

// Change or set password for authenticated user
crudRoutes.post('/user/change-password', async (c) => {
  const user = c.get('user');
  const { currentPassword, newPassword } = await c.req.json<{
    currentPassword?: string;
    newPassword: string;
  }>();

  if (!newPassword || newPassword.length < 6) {
    return c.json({ error: 'New password must be at least 6 characters.' }, 400);
  }

  const row = await c.env.DB.prepare(
    'SELECT password_hash, extra_json FROM users WHERE uid = ?'
  )
    .bind(user.uid)
    .first<{ password_hash: string | null; extra_json: string }>();

  if (!row) return c.json({ error: 'User not found' }, 404);

  if (row.password_hash) {
    if (!currentPassword) {
      return c.json({ error: 'Current password is required.' }, 400);
    }
    const valid = await verifyPassword(currentPassword, row.password_hash);
    if (!valid) {
      return c.json({ error: 'Incorrect current password.' }, 401);
    }
  }

  const newHash = await hashPassword(newPassword);
  const extra = { ...JSON.parse(row.extra_json || '{}'), hasPassword: true };
  await c.env.DB.prepare(
    `UPDATE users SET password_hash = ?, extra_json = ?, updated_at = datetime('now') WHERE uid = ?`
  )
    .bind(newHash, JSON.stringify(extra), user.uid)
    .run();

  return c.json({ ok: true, message: 'Password updated successfully' });
});

// ─── Global Collections (mirroring firestore.rules) ──────────────────────────

crudRoutes.get('/global/:table', async (c) => {
  const table = c.req.param('table');
  if (!GLOBAL_TABLES.has(table)) return c.json({ error: 'Invalid global collection' }, 400);

  const rows = await c.env.DB.prepare(`SELECT id, data FROM ${table}`).all<{
    id: string;
    data: string;
  }>();
  return c.json({
    items: rows.results.map((r) => ({ id: r.id, ...JSON.parse(r.data) })),
  });
});

crudRoutes.put('/global/:table/:id', async (c) => {
  const table = c.req.param('table');
  const id = c.req.param('id');
  if (!GLOBAL_TABLES.has(table)) return c.json({ error: 'Invalid global collection' }, 400);

  const user = c.get('user');
  const adminOnly = ['settings', 'coupons', 'storage_plans', 'announcements', 'song_requests'];
  if (adminOnly.includes(table) && !user.isAdmin) {
    return c.json({ error: 'Admin access required' }, 403);
  }

  const body = await c.req.json<Record<string, unknown>>();
  const payload = { ...body, id };
  await c.env.DB.prepare(`INSERT OR REPLACE INTO ${table} (id, data) VALUES (?, ?)`)
    .bind(id, JSON.stringify(payload))
    .run();

  return c.json({ id, item: payload });
});
