# Zero-Setup Client Deployment Guide

The backend URL, public publishable key, and Owner Phone View link are **baked in** so your client never has to create a Supabase account, paste URLs, or copy API keys.

---

## Pre-Configured Defaults

- **Supabase URL:** `https://mxflxqlnciwcxwcqeuqz.supabase.co`
- **Owner View URL:** `https://luminous-cocada-d8c2e7.netlify.app`
- **Build-time overrides:** Netlify env vars (`SUPABASE_URL`, `SUPABASE_ANON_KEY`) and GitHub Secrets (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `OWNER_VIEW_URL`) are **optional** now — they override the built-in defaults if set.

---

## Client Handover (30 Seconds)

1. Install `app/Simple-POS-release.apk` on the shop tablet.
2. Complete the 3-step welcome wizard (Shop Name → optional Owner Lock PIN → load preset menu or start empty).
   - Live sync to the Owner Phone turns on automatically with a unique **Shop Code**.
3. Open **Settings**:
   - **Owner Lock & Cashier Restrictions**: Set an Owner PIN or Password to protect Settings and restricted tabs (recommended, since the Owner Phone QR code includes the Owner Phone PIN for instant pairing).
   - **Owner Phone View**: Optionally change the **Owner Phone PIN** (default: `1234`) and tap **SAVE PIN & SYNC**.
4. **On the Owner's Phone**:
   - Scan the QR code in **Settings → Owner Phone View**.
   - It opens the live dashboard **immediately with zero typing**, saves the connection permanently in the phone browser, and auto-logs in on every revisit.
   - Tap **Install** (Add to Home Screen) so it opens like a normal app.
   - *(If you ever change the Owner Phone PIN, scan the QR code again.)*

---

## Rebuilding the APK

Run from the repository root with no arguments:

```powershell
.\scripts\build-client-apk.ps1
```

Outputs `app/Simple-POS-release.apk`. (Optional parameters `-SupabaseUrl`, `-AnonKey`, and `-OwnerViewUrl` override the defaults.)
