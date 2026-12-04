import fs from 'node:fs';
import path from 'node:path';
import admin from 'firebase-admin';

const SERVICE_ACCOUNT_PATH = process.env.GOOGLE_APPLICATION_CREDENTIALS || './serviceAccountKey.json';
const OUTPUT_SQL = './export.sql';

if (!fs.existsSync(SERVICE_ACCOUNT_PATH)) {
  console.error(`Missing Firebase service account JSON at: ${path.resolve(SERVICE_ACCOUNT_PATH)}`);
  console.error('Download it from Firebase Console -> Project Settings -> Service Accounts -> Generate new private key.');
  process.exit(1);
}

const serviceAccount = JSON.parse(fs.readFileSync(SERVICE_ACCOUNT_PATH, 'utf8'));
admin.initializeApp({
  credential: admin.credential.cert(serviceAccount),
});

const db = admin.firestore();

const USER_SUBCOLLECTIONS = [
  'categories',
  'files',
  'passwords',
  'contacts',
  'notes',
  'reminders',
  'important_dates',
  'notifications',
  'payments',
];

const GLOBAL_COLLECTIONS = [
  'settings',
  'announcements',
  'coupons',
  'storage_plans',
  'broadcast_history',
  'song_requests',
];

function sqlStr(val) {
  if (val === null || val === undefined) return 'NULL';
  return `'${String(val).replace(/'/g, "''")}'`;
}

function normalizeValue(val) {
  if (val === null || val === undefined) return val;
  if (typeof val.toDate === 'function') {
    return val.toDate().toISOString();
  }
  if (Array.isArray(val)) {
    return val.map(normalizeValue);
  }
  if (typeof val === 'object') {
    const out = {};
    for (const [k, v] of Object.entries(val)) {
      out[k] = normalizeValue(v);
    }
    return out;
  }
  return val;
}

async function run() {
  const lines = ['-- CloudGuard Firestore -> D1 Migration Export', `-- Generated: ${new Date().toISOString()}`, ''];
  let totalDocs = 0;

  // 1. Export Users & Subcollections
  const usersSnap = await db.collection('users').get();
  console.log(`Found ${usersSnap.size} users.`);

  for (const userDoc of usersSnap.docs) {
    totalDocs++;
    const uid = userDoc.id;
    const raw = normalizeValue(userDoc.data());
    const email = (raw.email || `${uid}@migrated.local`).toLowerCase();
    const username = raw.username || null;
    const displayName = raw.displayName || raw.name || null;
    const storageUsed = Number(raw.storageUsed || 0);
    const storageLimit = Number(raw.storageLimit || 5368709120);
    const authProvider = raw.authProvider || 'email';

    const extra = { ...raw };
    delete extra.email;
    delete extra.username;
    delete extra.displayName;
    delete extra.storageUsed;
    delete extra.storageLimit;

    lines.push(
      `INSERT OR REPLACE INTO users (uid, email, username, display_name, auth_provider, email_verified, storage_used, storage_limit, extra_json) VALUES (${sqlStr(uid)}, ${sqlStr(email)}, ${sqlStr(username)}, ${sqlStr(displayName)}, ${sqlStr(authProvider)}, 1, ${storageUsed}, ${storageLimit}, ${sqlStr(JSON.stringify(extra))});`
    );

    for (const sub of USER_SUBCOLLECTIONS) {
      const subSnap = await db.collection('users').doc(uid).collection(sub).get();
      if (subSnap.size > 0) {
        console.log(`  user ${uid} -> ${sub}: ${subSnap.size}`);
      }
      for (const doc of subSnap.docs) {
        totalDocs++;
        const data = { ...normalizeValue(doc.data()), id: doc.id };
        const json = JSON.stringify(data);
        if (sub === 'files') {
          const categoryId = typeof data.categoryId === 'string' ? data.categoryId : null;
          const isTrashed = data.isTrashed ? 1 : 0;
          const isHidden = data.isHidden ? 1 : 0;
          lines.push(
            `INSERT OR REPLACE INTO files (id, user_id, category_id, is_trashed, is_hidden, data) VALUES (${sqlStr(doc.id)}, ${sqlStr(uid)}, ${sqlStr(categoryId)}, ${isTrashed}, ${isHidden}, ${sqlStr(json)});`
          );
        } else {
          lines.push(
            `INSERT OR REPLACE INTO ${sub} (id, user_id, data) VALUES (${sqlStr(doc.id)}, ${sqlStr(uid)}, ${sqlStr(json)});`
          );
        }
      }
    }
  }

  // 2. Export Global Collections
  for (const col of GLOBAL_COLLECTIONS) {
    const snap = await db.collection(col).get();
    console.log(`Global ${col}: ${snap.size}`);
    for (const doc of snap.docs) {
      totalDocs++;
      const data = { ...normalizeValue(doc.data()), id: doc.id };
      lines.push(
        `INSERT OR REPLACE INTO ${col} (id, data) VALUES (${sqlStr(doc.id)}, ${sqlStr(JSON.stringify(data))});`
      );
    }
  }

  fs.writeFileSync(OUTPUT_SQL, lines.join('\n'), 'utf8');
  console.log(`\nDone! Exported ${totalDocs} documents to ${OUTPUT_SQL} (nothing was deleted from Firebase).`);
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
