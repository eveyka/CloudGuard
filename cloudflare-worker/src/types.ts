export interface Env {
  DB: D1Database;
  OTP_KV: KVNamespace;
  R2_BUCKET: R2Bucket;
  JWT_SECRET: string;
  ADMIN_UID: string;
  ADMIN_EMAIL: string;
  GOOGLE_CLIENT_ID?: string;
  SMTP_HOST: string;
  SMTP_PORT: string;
  SMTP_USER: string;
  SMTP_PASS: string;
  SMTP_FROM_NAME?: string;
}

export interface JwtUser {
  uid: string;
  email: string;
  isAdmin: boolean;
  exp: number;
}
