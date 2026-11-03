# Simple POS — Offline-First Wholesale POS (`kg` + `pc`) & Owner Phone View

**Simple POS** is a plain, self-sufficient point-of-sale system built for wholesale shops where most goods are sold **by the kilo** (`kg`, e.g., rice, sugar, feeds) alongside miscellaneous items sold **per piece** (`pc`, e.g., empty sacks, bottles).

It runs on a single Android tablet at the counter with **no printer, no barcode scanner, no user logins, and no internet requirement**. An optional one-way cloud mirror lets the shop owner check live sales and stock levels from a read-only phone web dashboard (PWA).

---

## Repository Structure

```text
.
├── app/         # Flutter Android tablet POS (SQLite WAL single source of truth)
├── owner-view/  # Static read-only owner phone dashboard (installable PWA)
├── supabase/    # Single SQL migration for the optional read-only cloud mirror
└── README.md    # Setup, daily operations, backup/restore, and deployment guide
```

---

## Key Design Guarantees

- **100% Offline-First:** Local SQLite (`sqflite` in `WAL` mode) is the single source of truth. Works in airplane mode from first launch. If the Owner Phone Link is not enabled, **zero network requests** are ever made.
- **Exact Integer Math (No Floats in Storage):**
  - Money is stored in **integer centavos** (`price_cents`, `total_cents`).
  - Stock and line quantities are stored in **integer milli-units** (`stock_milli`, `qty_milli` = grams for `kg` items, or `pieces × 1000` for `pc` items).
  - Kilo line totals use integer half-up rounding: `round(price_per_kg_cents × kg)`.
  - *"₱ Worth"* kilo conversion computes grams to 3 decimal places (`round(peso_cents × 1000 / price_per_kg_cents)`). Because quantities are stored to the nearest 1 gram (`0.001 kg`), the resulting line total matches the target peso amount within **±₱0.01** (1-gram quantization rounding).
- **Atomic Stock Transactions:** Every sale, void, restock, and physical count updates `items.stock_milli` by a delta **and** inserts an immutable `stock_movements` audit row inside a single SQLite transaction. UI state never overwrites absolute stock.
- **Never Blocks a Sale:** Wholesale weights vary slightly per sack. Low stock highlights in **amber**; zero or negative stock highlights in **red** (`Out` / negative balance), and checkout is never blocked.
- **Daily Asia/Manila Receipt Numbers:** Receipts follow `YYYYMMDD-0001` and reset automatically each business day (`Asia/Manila`, UTC+8).

---

## 1. Installing on the Shop Tablet (Sideload APK)

### Prerequisites (Build Machine)
- Flutter SDK (`3.x` stable) with Android toolchain configured.

### Build the Release APK
```powershell
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The signed/release-ready APK is output to:
```text
app/build/app/outputs/flutter-apk/app-release.apk
```

### Sideload onto the Android Tablet
1. Copy `app-release.apk` to the Android tablet via USB cable, SD card, Quick Share / Bluetooth, or Google Drive.
2. On the tablet, open the **Files** app and tap `app-release.apk`.
3. If prompted, allow **"Install unknown apps"** for the Files app, then tap **Install**.
4. Open **Simple POS** — you can turn on **Airplane Mode** immediately; no internet connection is required.

---

## 2. First-Launch Setup

On first launch, Simple POS walks through a 1-minute setup screen:

1. **Shop Name & Receipt Footer:** Enter your store name (e.g., *Mabuhay Grains & Feeds*) and an optional thank-you line shown on digital receipts.
2. **Optional Settings PIN (4–6 digits):**
   - Selling at the counter and viewing reports **never** require a PIN.
   - If set, the PIN protects only: **Void Sale**, **Stock Adjust / Physical Count**, **Item & Price Edits**, **Backup / Restore**, and **Settings**.
3. **Starting Catalog:**
   - Choose **Load Wholesale Sample Items** (preloads realistic `kg` and `pc` items so you can test right away), or
   - Choose **Start with Empty Catalog** to enter your own items immediately under the **Items** tab.

---

## 3. Daily Use at the Counter

### Selling Items (`POS` Screen)
- **Filter & Search:** Tap category tabs at the top or search by item name.
- **Stock Badges & Contained Item Photos on Every Tile:**
  - Normal stock: e.g., `48.5 kg left` or `12 pcs left` (sub-kilo weights also show grams, e.g., `250 g`)
  - Low stock (`≤` item's low-stock alert level): **Amber badge**
  - Zero or negative stock (`≤ 0`): **Red badge** (`Out` or `-2.5 kg` — still sellable)
  - Optional item photos appear inside a neat `46×46` framed box inside the tile (`BoxFit.contain`) so the item name, price, and stock badge are never obscured.
- **Kilo & Gram (`kg` / `g`) Items:** Tap an item tile to open the **3-Mode Weight Dialog**:
  - **Kilograms (`kg`):** Enter up to 3 decimals (e.g., `12.5` or `0.750`) or tap quick buttons (`0.25`, `0.5`, `1`, `5`, `10`, `25`, `50` kg).
  - **Grams (`g`):** Enter whole grams directly (e.g., `250` for `250 g` = `0.250 kg`) or tap quick buttons (`50g`, `100g`, `200g`, `250g`, `500g`, `750g`, `1000g`).
  - **Peso Amount (`₱ Worth`):** Switch to **₱ Worth** mode and enter a peso target (e.g., `₱200` worth of rice at `₱52.00/kg` → computes `3.846 kg`).
- **Per-Piece (`pc`) Items:** Each tap adds `1 pc` to the cart. Tap `+`, `−`, or the quantity badge in the cart to edit pieces or remove a line.
- **End-of-Day Sales (`End Day` / `Day Locked` Button in Top Bar):**
  - Tap **End Day** in the top bar of the POS counter to review Today's gross sales, Cash/GCash/Other breakdown, and total `kg`/`g`/`pcs` sold.
  - Tap **PUSH & LOCK DAY SALES** to finalize and lock Today's sales on the tablet, save an automatic local backup, and push the locked day summary to Supabase.
  - Once locked, no further sales or voids can be recorded for Today unless unlocked with the Owner/Settings PIN.

### Today-Only Default View & PIN-Protected Past Dates
- **Primary Tablet Persistence:** All items, photos, receipts, stocks, active cart items, and EOD locks are saved immediately in the tablet's local SQLite database (with automatic WAL checkpointing when the app pauses or reopens). Reopening or refreshing the app never loses data.
- **Today-Only Default View:** Both **Receipts** and **Reports** show **only Today's** receipts and progress by default.
- **PIN Required for Other Dates:** Tapping **Other Dates (PIN)** on the Receipts or Reports screen requires entering the Settings/Owner PIN (or creating one if none was set yet) before viewing historical dates. Once unlocked, a **Lock to Today Only** button lets you relock history immediately.

### Managing Stock (`Stock` Screen)
- Filter by **All**, **Low Stock**, or **Out of Stock**.
- Both **`+ Add Stock`** and **`Set Actual Count`** let you toggle between **Kilograms (`kg`)** and **Grams (`g`)** when entering weights for weight-based items.
- **`History`:** View recent `sale`, `void`, `restock`, and `count` movements for any item.

### Managing Catalog & Item Photos (`Items` Screen)
- Add new items (`kg` or `pc`), update prices, set low-stock thresholds and starting stock in either **`kg`** or **`g`**, or deactivate discontinued items without losing historical receipts.
- **Optional Item Photo with Built-in Cropper:** Tap **Choose Photo** (or **Camera**) when adding/editing an item. A built-in interactive **Crop & Fit** dialog lets you pinch/zoom, drag, rotate 90°, or switch between **Crop Square** and **Fit Whole Photo** so any photo fits cleanly inside the item box (`200×200` PNG stored directly in SQLite and synced to Supabase).

### Viewing Sales & Exporting CSV (`Reports` Screen)
- Filter by **Today**, **Last 7 Days**, **Last 30 Days**, or a **Custom Date Range**.
- View gross revenue, completed sale count, average basket, **quantity sold per item** (`kg` and `pcs`), top-selling items, and current low/out-of-stock alerts.
- Tap **Export CSV** to share a spreadsheet-ready CSV summary via the Android share sheet.

---

## 4. Offline Backup & Restore

Even if you never connect the tablet to Wi-Fi, your data is protected two ways:

1. **Automatic Daily Rotating Backups (Keep 7):**
   - Once per day, Simple POS automatically writes a clean SQLite snapshot (`simple_pos_YYYY-MM-DD.db`) to app-external storage (`Android/data/com.simplepos.simple_pos/files/backups/`) and prunes backups older than the latest 7 files.
2. **Manual "Backup Now" (`Settings` → `Backup & Restore`):**
   - Tap **Backup Now** to create a verified snapshot and open the Android share sheet. Save it to a USB flash drive, SD card, another phone via Quick Share, or Google Drive.
3. **Validated Restore:**
   - Tap **Restore from Backup File** and pick any `.db` backup file.
   - Simple POS verifies the SQLite schema version (`v1`) and displays a preview of **Items**, **Sales**, and **Stock Movements** inside the backup before asking for final confirmation.

---

## 5. Optional: Owner Phone Link Setup (Supabase Free Tier + Static PWA)

If the owner wants to check shop sales and stock remotely from a phone, set up the one-way cloud mirror once. The tablet remains the authority; if shop Wi-Fi drops, the counter keeps selling with zero errors and quietly catches up later.

### Step A — Create a Free Supabase Project
1. Sign up / log in at https://supabase.com and create a **Free** project.
2. In the Supabase dashboard, open **SQL Editor** → **New query**.
3. Copy the entire contents of `supabase/migrations/20261103000000_simple_pos_mirror.sql`, paste it into the editor, and click **Run**.
   - This creates the mirror tables with strict Row-Level Security (zero direct `anon` table access) and two `SECURITY DEFINER` RPCs: `push_batch` (authenticated by the tablet's device secret hash) and `owner_summary` (authenticated by shop code + owner PIN hash).
4. Go to **Project Settings → API** and copy:
   - **Project URL** (e.g., `https://abcdefghijklm.supabase.co`)
   - **Project API Key (`anon` `public`)**

### Step B — Host `owner-view/` on Any Free Static Host
`owner-view/` is pure static HTML/CSS/JS with zero runtime dependencies. You can deploy `owner-view/` directly, or generate a clean `dist/` folder first:

```powershell
cd owner-view
npm run build
# Static bundle is written to owner-view/dist/
```

Deploy `owner-view/dist/` (or `owner-view/`) for free using any of:
- **Netlify Drop:** Drag and drop the `owner-view/dist` folder at https://app.netlify.com/drop
- **Cloudflare Pages:** Upload `owner-view/dist` via Direct Upload in Cloudflare Pages.
- **GitHub Pages:** Serve the `owner-view/` directory from GitHub Pages.

Note your deployed HTTPS URL (e.g., `https://my-shop-view.netlify.app`).

### Step C — Configure on the Shop Tablet & Scan the QR Code
1. On the tablet, go to **Settings → Owner Phone Link** and toggle **Enable Owner Phone Link** ON.
2. Paste:
   - **Owner View Web URL** (from Step B)
   - **Supabase Project URL** (from Step A)
   - **Supabase Anon Key** (from Step A)
   - **Owner Phone PIN** (choose a 4–8 digit PIN the owner will use on their phone)
3. Note the auto-generated **Shop Code** (e.g., `SHOP-A1B2C3`), then tap **Save Link Settings** and **Sync Now**.
   - The tablet pushes unsynced sales, sale lines, stock movements, and an items snapshot every **2 minutes** and after every sale or stock change. Only a small `"Last synced HH:mm"` chip in Settings shows sync time — nothing ever appears on the POS counter screen.
4. **On the Owner's Phone:**
   - Scan the **QR code** displayed in tablet Settings.
   - It opens your hosted `owner-view` URL with the Supabase URL, anon key, and Shop Code prefilled.
   - Enter the **Owner Phone PIN** once and tap **Open Dashboard**.
   - *(Optional)* Tap **"Add to Home Screen"** (iOS Safari Share menu) or **"Install App"** (Android Chrome banner/menu) to install **Simple POS Owner** as a full-screen phone app.
   - The phone view auto-refreshes every **60 seconds** and clearly shows **`Data as of <last tablet sync time>`** so you always know if the shop tablet is offline.

---

## 6. Changing or Replacing the Shop Tablet

Moving to a new Android tablet takes less than 5 minutes:

1. **On the Old Tablet (or from your latest saved backup):**
   - If the old tablet still turns on: connect to Wi-Fi (if using Owner Phone Link) and tap **Sync Now** once, then go to **Settings → Backup & Restore → Backup Now** and save the `.db` file to a USB drive, Google Drive, or send via Quick Share.
   - If the old tablet broke: grab your most recent shared `.db` backup (or pull the latest `simple_pos_YYYY-MM-DD.db` from `Android/data/com.simplepos.simple_pos/files/backups/` if storage is accessible).
2. **On the New Tablet:**
   - Sideload `app-release.apk` and complete or skip the quick first-launch prompt.
   - Open **Settings → Backup & Restore → Restore from Backup File** and select your `.db` backup file.
   - Verify the item, receipt, and movement counts shown in the confirmation dialog, then tap **Restore**. All items, stock balances, receipt counters, settings, and PINs are restored identically.
3. **Reconnect Owner Phone Link (if used):**
   - If you used Owner Phone Link, verify your Supabase URL, Anon Key, Shop Code, and Owner PIN in **Settings → Owner Phone Link** and tap **Save Link Settings** → **Sync Now** so the new tablet continues pushing to the exact same shop code on the owner's phone.

