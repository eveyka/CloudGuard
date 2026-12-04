import { Hono } from 'hono';
import { Env, JwtUser } from './types';

export const r2Routes = new Hono<{ Bindings: Env; Variables: { user: JwtUser } }>();

// Upload a file directly to R2 via Worker binding (scoped under users/<uid>/...)
r2Routes.put('/upload', async (c) => {
  const user = c.get('user');
  const key = c.req.query('key');
  if (!key) return c.json({ error: 'key query param is required' }, 400);

  // Enforce user namespace isolation unless admin
  if (!user.isAdmin && !key.startsWith(`users/${user.uid}/`)) {
    return c.json({ error: 'Forbidden object key' }, 403);
  }

  const contentType = c.req.header('Content-Type') || 'application/octet-stream';
  const body = await c.req.arrayBuffer();

  await c.env.R2_BUCKET.put(key, body, {
    httpMetadata: { contentType },
  });

  return c.json({ ok: true, key, size: body.byteLength });
});

// Stream/download a file from R2
r2Routes.get('/download', async (c) => {
  const user = c.get('user');
  const key = c.req.query('key');
  if (!key) return c.json({ error: 'key query param is required' }, 400);

  if (!user.isAdmin && !key.startsWith(`users/${user.uid}/`)) {
    return c.json({ error: 'Forbidden object key' }, 403);
  }

  const obj = await c.env.R2_BUCKET.get(key);
  if (!obj) return c.json({ error: 'File not found' }, 404);

  const headers = new Headers();
  obj.writeHttpMetadata(headers);
  headers.set('etag', obj.httpEtag);
  return new Response(obj.body, { headers });
});

// Delete a file from R2
r2Routes.delete('/object', async (c) => {
  const user = c.get('user');
  const key = c.req.query('key');
  if (!key) return c.json({ error: 'key query param is required' }, 400);

  if (!user.isAdmin && !key.startsWith(`users/${user.uid}/`)) {
    return c.json({ error: 'Forbidden object key' }, 403);
  }

  await c.env.R2_BUCKET.delete(key);
  return c.json({ ok: true, key });
});
