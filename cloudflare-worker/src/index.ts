import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { Env, JwtUser } from './types';
import { verifyJwt } from './crypto';
import { authRoutes } from './auth';
import { crudRoutes } from './crud';
import { r2Routes } from './r2';

const app = new Hono<{ Bindings: Env; Variables: { user: JwtUser } }>();

app.use('*', cors());

app.get('/health', (c) => c.json({ ok: true, service: 'cloudguard-api' }));

// Public auth routes
app.route('/auth', authRoutes);

// Public read routes for storage_plans and announcements (matching firestore.rules)
app.get('/public/:table', async (c) => {
  const table = c.req.param('table');
  if (table !== 'storage_plans' && table !== 'announcements') {
    return c.json({ error: 'Not public' }, 403);
  }
  const rows = await c.env.DB.prepare(`SELECT id, data FROM ${table}`).all<{
    id: string;
    data: string;
  }>();
  return c.json({ items: rows.results.map((r) => ({ id: r.id, ...JSON.parse(r.data) })) });
});

// JWT Auth middleware for /api/* (supports Authorization header or ?token= for media players)
app.use('/api/*', async (c, next) => {
  const authHeader = c.req.header('Authorization') || '';
  const queryToken = c.req.query('token') || '';
  const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : queryToken;
  if (!token) return c.json({ error: 'Missing Authorization token' }, 401);

  const user = await verifyJwt(token, c.env.JWT_SECRET);
  if (!user) return c.json({ error: 'Invalid or expired token' }, 401);

  c.set('user', user);
  await next();
});

app.route('/api', crudRoutes);
app.route('/api/r2', r2Routes);

export default app;
