# Novus Ops Hub — Plant 1730, Buena Park

A set of web pages for the plant's daily DDS meeting, weekly staff meeting and KPIs.
Hosted free on GitHub Pages; data comes from Supabase, Power Automate and L2L.

## Pages

| Page | File | What it's for |
|---|---|---|
| Login | `index.html` | Email + password (Supabase accounts), forgot-password link |
| Hub | `hub.html` | Start page; opens the DDS |
| Announcements | `dds-announcements.html` | DDS announcement cards |
| Dashboard | `dds-dashboard.html` | Department metrics, OEE, Code Reds, status bar |
| Data Entry | `data-entry.html` | Each department types its daily numbers; checked, logged, shown on the Dashboard right away |
| Weekly KPIs | `weekly-kpis.html` (shows `kpi-boards.html`) | Weekly KPI boards |
| Play Call | `play-call.html` | Plays assigned per manager |
| Needs Action | `needs-action.html` | Open action items |
| Weekly Staff Meeting | `weekly-staff-meeting.html` | Department updates and lean ideas |
| Lean Initiatives | `lean-initiatives.html` | Every lean idea across departments, with savings totals |
| Settings (admins) | `settings.html` | Layout, tabs, status rules, banner, kiosk/TV mode and more |

Shared files every page loads: `novus-styles.css`, `novus-core.js`, `novus-settings.js`,
`novus-interactions.js`, `supabase-config.js`.

## Setup (all in the browser, about 30 minutes)

### 1. Supabase — turn off public sign-ups
**Authentication → Sign In / Providers** → turn **off** "Allow new users to sign up".
Now only accounts you create can sign in.

### 2. Supabase — create your own account first
**Authentication → Users → Add user → Create new user**: your work email, a strong password
(12+ characters), tick **Auto Confirm User**. The first account becomes the admin.

### 3. Supabase — build the database
1. **SQL Editor → New query** → paste all of `supabase_full_setup.sql` → **Run**.
2. The results panel should list **16** tables.
3. Check: **Table Editor → profiles** shows your email with role `admin`.

### 4. Supabase — copy three values
**Connect** (top of the project) or **Project Settings → API Keys**:
- **Project URL** — like `https://abcdxyz.supabase.co`
- **Publishable key** — starts with `sb_publishable_` (goes in the website)
- **Secret key** — starts with `sb_secret_` (goes ONLY in GitHub Secrets, step 7 — never in a file)

### 5. Put the URL and Publishable key into `supabase-config.js`
Before uploading, open `supabase-config.js` in Notepad. Near the top, replace
`https://YOUR-PROJECT-ID.supabase.co` and `sb_publishable_YOUR-KEY` with your values.
Keep the quote marks. Save.

### 6. Upload everything to GitHub
1. Open the repo on github.com (branch **main**) → **Add file → Upload files**.
2. Open this unzipped folder, select **everything inside it** (Ctrl+A, including the
   `.github` folder) and drag it onto the page.
   Drag the contents, not the folder itself.
3. Commit message `Secure Ops Hub update` → **Commit changes**.

### 7. GitHub — secrets for the L2L sync
Repo **Settings → Secrets and variables → Actions → New repository secret**, add:
- `SUPABASE_URL` = your Project URL
- `SUPABASE_SECRET_KEY` = your Secret key
- `L2L_API_KEY` = a **new** L2L key (the old one was public in `config.py` — create a new
  one in L2L and disable the old one). If `L2L_API_KEY` already exists, click it → **Update**.

Then **Actions → Sync L2L data → Run workflow**, with start date `2026-09-01` and end date
today, to load the L2L history into Supabase (takes a few minutes). After that it runs
by itself every 3 hours.

### 8. Delete old files from the repo
Uploading never deletes. For each file: open it on github.com → **···** → **Delete file** → commit.
For a folder: open it → **···** → **Delete directory**.

**Must delete** (private or business data that is public on the website):
- `config.py` — your old L2L API key
- `l2l-data.json` — OEE, downtime, Code Reds (now in Supabase behind the login)
- `kpi-data.json` — weekly KPIs (now in Supabase behind the login)

**Should delete** (no longer used, or duplicates):
- `sharepoint-config.js`, `download`, `weekly_kpi_data.sql`, `app_settings.sql`
- `l2l-sync.yml` in the top folder only (keep `.github/workflows/l2l-sync.yml`)
- `README (6).md`, `README (7).md`, `dashboard-data (1).json` … `(7)`, `l2l-data (1).json` … `(6)`
- every `.pyc` file, the `__pycache__` folder, and the `1710`, `1720`, `1740` folders

**Delete later:** `dashboard-data.json` (Power Automate's copy of the Excel data) is still
public on the website. Once every department enters its numbers on the Data Entry page,
turn off the Power Automate flow and delete this file. The dashboard keeps working without it.

### 9. Add everyone else
**Authentication → Users → Add user → Create new user** for each person (work email,
temporary password, **Auto Confirm User**). They start as **viewers**. In the app:
**··· → Settings → Users** → switch anyone who enters or changes data to **Admin**.
They can set their own password with **Forgot password?** on the login page.

### 10. Check
1. **Actions** tab: wait for **pages build and deployment** to show a green tick.
2. Open the site, press **Ctrl+Shift+R**, sign in with your email and password.
3. Post a test announcement → it appears in Supabase → **Table Editor → announcements**.
4. Open the site in a private/incognito window without signing in → you land on the login page.

## Security — what protects what
| Risk | Protection |
|---|---|
| Passwords visible in the page | Gone. Sign-in is Supabase email + password; passwords are never in any file. |
| Someone changes data without signing in | The database refuses: no sign-in, no access. |
| A viewer changes data | The database refuses: only admins can write, whatever the page shows. |
| Someone saves under another person's name | "Entered by" is filled in by the database from the sign-in. |
| A viewer makes themselves admin | Only admins can change roles; no one can change their own role in Settings. |
| Typed text running as code on the TV screens | All typed text is shown as plain text. |
| L2L and KPI numbers on the public website | Stored in Supabase, readable only after sign-in. |
| Secret keys leaking | The Secret key and L2L key live only in GitHub Secrets. |
| A shared PC left signed in | Settings → Security → "Log out after no activity". |

## Data Entry — how it works
- One form per department: HR & Training, Quality & Sanitation, Production (one per line),
  Costs, SAP, Warehouse and Inventory Control (one per site: Buena Park, Cerritos), Maintenance.
- Admins can enter and edit; viewers can only look.
- Percent boxes take the number you'd say out loud (97.5), and are saved as a fraction (0.975) like the workbook.
- Attainment, Fill Rate %, Completion % and Total Overtime are worked out automatically.
- Each box shows the last value entered ("Last: 49 · Wed, Dec 10") to catch typos.
- Bad values are refused (negative counts, percents over 100, letters in number boxes).
- A blank box means "not entered" — the Excel value for that day still shows, if there is one.
- OEE, Downtime and Code Red/Yellow are not on the forms: they come from L2L.
- Every save is recorded in `daily_entries_log` with who, when, the old values and the new ones.
  The last 15 changes per department show at the bottom of the page.
- Once every department enters here, the Power Automate flow can be turned off.

## Moving old data across (optional)
Your old Supabase project still holds the old announcements, actions, plays and staff-meeting
entries. For each table: old project **Table Editor** → open the table → **Export → CSV**;
new project → same table → **Insert → Import data from CSV**.

## Weekly KPI uploads (only if you use them)
`sync_kpis.bat` and the Power Automate flow (`README_AUTOMATION.md`, `README_EXCEL_AUTOMATION.md`)
need the new **Project URL** and the **Secret** key (`sb_secret_...`), sent in the `apikey` header only.


## Where the data comes from
| Data | Source | File / table |
|---|---|---|
| Department metrics | **Data Entry page** (wins for the same day) | Supabase `daily_entries` (+ `daily_entries_log` for every change) |
| Department metrics (older / still in Excel) | Excel → Power Automate | `dashboard-data.json` (public — retire it, see step 8) |
| OEE, downtime, Code Red/Yellow | L2L → GitHub Action every 3 h | Supabase `l2l_data` |
| Announcements, actions, plays, staff meeting, widgets | Supabase | see `supabase_full_setup.sql` |
| Weekly KPIs | Excel → uploader | Supabase `weekly_kpi_data` |
| Admin settings | Settings page | Supabase `app_settings` |
