# Zero-Setup Client Deployment Guide

This setup keeps **all technical configuration on your side** so your client never has to create a Supabase account, paste URLs, or copy API keys.

---

## Part 1 — Developer One-Time Setup

1. **Create the Cloud Database (Supabase)**
   - Create one free project at `https://supabase.com`.
   - Open **SQL Editor**, paste and run `supabase/migrations/20261103000000_simple_pos_mirror.sql`.
   - From **Project Settings → API**, copy:
     - **Project URL** (`SUPABASE_URL`)
     - **Anon Public Key** (`SUPABASE_ANON_KEY`)

2. **Deploy the Owner Phone View (Netlify)**
   - Connect this repo to Netlify (it uses `netlify.toml` automatically, running `node build.mjs` in `owner-view/`).
   - In Netlify **Site Configuration → Environment Variables**, add:
     - `SUPABASE_URL`
     - `SUPABASE_ANON_KEY`
   - Deploy and copy your live link (`OWNER_VIEW_URL`, e.g. `https://your-shop-owner.netlify.app`).
   - Because those variables are baked in at build time, the client login screen hides technical connection settings completely — it only asks for **Shop Code** and **Owner PIN**.

3. **Build the Pre-Configured Client APK**
   - **Local build (PowerShell):**
     ```powershell
     .\scripts\build-client-apk.ps1 `
       -SupabaseUrl "https://xxxxxxxx.supabase.co" `
       -AnonKey "eyJhbGciOi..." `
       -OwnerViewUrl "https://your-shop-owner.netlify.app"
     ```
     Outputs `app/Simple-POS-release.apk`.
   - **Or GitHub Actions:** Add `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `OWNER_VIEW_URL` as **Repository Secrets** in GitHub; every push to `main` automatically builds a pre-configured APK artifact.

---

## Part 2 — Client Handover (30 Seconds)

1. Install `Simple-POS-release.apk` on the shop tablet.
2. Complete the 3-step welcome wizard (Shop Name → optional Owner PIN → load preset menu or start empty).
   - Live sync to the Owner Phone turns on automatically with a unique **Shop Code**.
3. Open **Settings**:
   - **Owner Lock & Cashier Restrictions**: Pick an Owner PIN or Password and choose *Strict Cashier*, *Trusted Staff*, or customize individual toggles.
   - **Owner Phone View**: Optionally change the **Owner Phone PIN** (default: `1234`) and tap **SAVE PIN & SYNC**.
4. **On the Client's Phone**:
   - Scan the QR code shown in **Settings → Owner Phone View**.
   - Enter the **Owner Phone PIN** once and tap **Install** (Add to Home Screen).
