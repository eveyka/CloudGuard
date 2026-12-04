# CloudGuard: Cloudflare Setup & Migration Guide

## 1. Cloudflare Worker & D1 Setup
```powershell
cd cloudflare-worker
npx wrangler login
npx wrangler d1 create cloudguard-db
npx wrangler kv namespace create OTP_KV
```
- Copy the generated `database_id` and KV `id` into `cloudflare-worker/wrangler.toml`, and set your existing `bucket_name` and `SMTP_USER`.
- Initialize the D1 tables:
```powershell
npx wrangler d1 execute cloudguard-db --remote --file=./schema.sql
```
- Set secrets (never commit these):
```powershell
npx wrangler secret put JWT_SECRET
npx wrangler secret put SMTP_PASS
```
  *(For Gmail SMTP, use a Gmail App Password for `SMTP_PASS`.)*
- Deploy the Worker:
```powershell
npx wrangler deploy
```

## 2. Migrate Old Firestore Data to D1 (Zero Deletion)
1. In Firebase Console -> Project Settings -> Service Accounts -> **Generate new private key**, save it as `migration/serviceAccountKey.json`.
2. Export Firestore to SQL:
```powershell
cd migration
npm install
node migrate.mjs
```
3. Import `export.sql` into Cloudflare D1:
```powershell
cd ../cloudflare-worker
npx wrangler d1 execute cloudguard-db --remote --file=../migration/export.sql
```
