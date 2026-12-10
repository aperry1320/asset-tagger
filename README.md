# Asset Tagger (v2.4.1)

**Homepage:** https://asset-tagger.com/ ·
**App (sign in):** https://asset-tagger.com/app/ ·
**Live demo with sample data (no account):** https://asset-tagger.com/app/?demo=1 ·
**Showcase page:** https://asset-tagger.com/demo/

(The old address https://aperry1320.github.io/asset-tagger/ forwards to https://asset-tagger.com/. `www.asset-tagger.com` forwards too.)

## What changed in v2.4.1 (video in the hero)
- The demo video now sits **in the hero, on the right** (it replaced the phone screenshot), labelled "See it in action", so it is on the first screen on desktop and starts just below the buttons on phones. The poster, `preload="none"` and the transcript are unchanged; the video appears only once.
- New **Watch the Video** button in the hero (next to Try the Demo and Sign In) scrolls to the video and starts playing it. If the browser blocks playback with sound, the visitor just taps play.
- How It Works keeps a "Watch the video walkthrough" link instead of a second player. A "Video" link was added to the top menu.

## What changed in v2.4.0 (company homepage)
- **`/` is now the company homepage** (`index.html`, `home.css`, `home.js`): what Asset Tagger does, a 5-step "How it works" with real app screenshots and equipment photos, the narrated demo video (`media/`), equipment covered, services (no prices), a founder note, and an email contact. **Sign In** goes to `/app/`; **Try the Demo** goes to `/app/?demo=1`.
- **The app moved to `/app/`** (`app/index.html`, `app/app.js`, `app/styles.css`, `app/sw.js`, `app/manifest.webmanifest`, `app/vendor/`). It has its own service worker (scope `/app/`, cache `asset-tagger-app-v…`) and manifest (`start_url` is the app, so installed home-screen apps open the app, not the homepage). Browser storage is per site address, not per path, so existing data, sign-ins and offline queues carry over.
- **Old links keep working.** `home.js` (loaded first on the homepage) instantly forwards to `/app/` when the address has `demo=1`, `local=1`, `code=`, auth parameters (`access_token`, `type=`, `error…`) in the query or hash, a scanned label link (`#/…`), or when it is opened as an installed home-screen app. The query and hash are kept. So flyer QR codes (`/?demo=1`), printed "Link" labels, and password-reset / invite emails still land in the app.
- **Old service worker retired.** The root `sw.js` is now a clean-up worker: it deletes the old root caches and unregisters itself, so returning visitors get the new homepage (the first visit after the update may still show the old app once; the next visit shows the homepage).
- `manage-users` edge function v7: default invite/reset destination is `https://asset-tagger.com/app/`. CORS allow-list unchanged.
- The homepage has its own strict Content-Security-Policy (no inline scripts; media only from this site).

Offline-first, mobile-first web app for tagging HVAC / mechanical equipment on job sites
(AHUs, RTUs, chillers, boilers, pumps, VAVs, FCUs, exhaust fans, cooling towers, heat exchangers, VRF units…) plus electrical panels and fire & life safety equipment.

Plain static files, no build step. Since v2.0, sign-in, roles and team sync use Supabase (see below); data is cached in the phone's browser (IndexedDB) so it works offline.

## Security (v2.3.1)
- Every table has row-level security: people only see the sites they are assigned to; logged-out visitors see nothing. Admins only see people who share one of their sites.
- Roles can only be changed by the God account (enforced in the database and in the `manage-users` function). QR sign-off proof is stamped with the signed-in account by the database.
- Photos bucket is private, limited to images (10 MB), and scoped to the site folder.
- The app page has a Content-Security-Policy (scripts only from this site; network only to this Supabase project). All vendor libraries are self-hosted (no CDNs).
- The browser only holds the publishable key; the service-role key lives only inside the edge function's environment.
- Dashboard settings to keep on: Site URL = `https://asset-tagger.com/` (and keep `https://aperry1320.github.io/asset-tagger/` in the Redirect URLs list), sign-ups off (invite only), leaked-password protection on, minimum password length 8+.

## Electrical + fire & life safety types (v2.3.0)
Thirteen new equipment types (25 in all), grouped in the type picker under **HVAC & mechanical / Electrical & critical power / Fire & life safety / Other**:
Electrical Panel (panelboards, switchboards, MCC), Automatic Transfer Switch (ATS), Generator (emergency / standby, NFPA 110), UPS, Battery String / Cabinet, PDU, CRAC / CRAH (data-center cooling – keeps Filters & belts), Fire Alarm Panel (FACP), Sprinkler Riser / Valves, Fire Pump, Fire Extinguisher,
Fire / Smoke Damper, Emergency / Exit Light. Each has a default inspection checklist (editable like the others), a typical life
(battery strings 5 yrs – VRLA 4–5, set 15–20 for wet cells – UPS 12, PDU 20, CRAC/CRAH 15, panels 30, ATS 25, generator 25, FACP 15, sprinkler 25, fire pump 25, extinguisher 12, dampers 20, emergency lights 10), tag-prefix recognition (EP-, MDP-, MCC-, ATS-, GEN-, UPS-, BATT-, PDU-, CRAH-, CRAC-, FACP-, SR-, FP-, FE-, FSD-, EL-…) and sample assets in demo mode.
Checklist wording references NFPA 70B, 72, 25, 10, 80/105 and 101 as **general guidance only** – follow the edition your AHJ adopts.
Same fields as every other type (capacity/size, voltage/phase, fed from, power panel…); the Filters & belts card is hidden for the electrical / fire types (kept for UPS and CRAC / CRAH).
Electrical panels, ATSs and generators can be picked as a "Fed from" source like any tag (e.g. ATS-1 fed from MDP-1, GEN-1). No database change: equipment type is a free-text column.

## QR-verified sign-off (v2.1.0)
- Completing an inspection and marking a filter/belt **Replaced** are locked until the user scans **that asset's** QR tag
  (camera, or "Scan from photo") in the current browser session (kept 4 hours, per tab). A scan of a different tag is
  rejected ("You scanned VAV-1, but this is AHU-1"); the sign-off scanner has no type-the-tag box, and typed tags on the
  main scanner open the asset but never unlock sign-off.
- Locked state: amber **🔒 Sign-off locked** card with **📷 Scan tag to sign off**, and a greyed **🔒 Complete** button
  (tapping it opens the scanner). After a matching scan the card turns green and **Complete (n/n)** unlocks.
- Scanning a tag from the main scan screen counts as proof for that asset and offers its in-progress / overdue /
  due-this-month inspection (**Start / Continue inspection**), already unlocked.
- Proof saved on the record: `scanVerified`, `scanAt`, `scanBy`, `scanById`, `scanMethod` (camera / photo / demo) on
  inspections and `replacedProof{date, ...}` on filters/belts. Shown as **✓ Verified by QR scan** in the inspection view,
  history (✓ QR), printable report ("Sign-off proof"), email/share text, and Excel (QR Verified / QR Scan Time / QR
  Scanned By; "Replaced – QR Verified" on parts lists). Reopening an inspection clears its proof; hand-editing a
  last-replaced date drops that part's proof. Older records show "Not QR-verified".
- Demo mode (`?demo=1`) adds a clearly labeled **🧪 Simulate scan (demo only)** button in the sign-off scanner.
- Database: migration `20261201000001_scan_proof.sql` adds `scan_verified, scan_at, scan_by, scan_by_id, scan_method`
  to `inspections` and `last_scan_verified, last_scan_at, last_scan_by, last_scan_by_id` to `parts` (filled by the
  existing trigger from `assets.data`; RLS unchanged). The offline queue syncs the proof as part of the asset record.

## Roles & permissions (v2.2.0)

| | **God** (owner) | **Admin** (site manager) | **Tech** (role value `user`) |
|---|---|---|---|
| Sites | Create, edit, delete any site | Edit details of their own sites (name, parts emails). No create/delete | View assigned sites |
| Equipment (assets) | Add / edit / delete / duplicate / import, status, nameplate photos | View only | View only |
| People | Invite anyone, set roles, assign Admins & Techs anywhere | Invite Techs, add/remove Techs on **their** sites | — |
| Maintenance procedures | All-sites checklists (Settings), per-site & per-unit | Per-site checklist per equipment type (**this site only** – other sites keep theirs) and per-unit steps / interval / "only this unit's steps" | — |
| Maintenance | Inspections, QR sign-off, filters/belts replaced, reopen/delete completed inspections | Same as God | Inspections, QR sign-off, filters/belts replaced, mark deficiencies resolved. Can't reopen/delete a completed inspection |
| Equipment notes | Add; edit/delete anyone's | Add; delete own | Add; delete own |

* **One permission map** (`PERMS` in `app/app.js`) drives every button: hidden or shown with a short 🔒 reason ("Status: God only").
* **Enforced on the server too** (migration `20261201000002_role_permissions.sql`): asset insert/delete, site delete, all-sites templates and nameplate photos are God-only by RLS. A `BEFORE UPDATE` trigger (`private.guard_asset_write`) merges what a non-God user sent into the stored asset field by field: Admins can change only the per-unit procedure (`inspExtra`, `inspFreq`, `inspOwn`), Techs/Admins can change filter/belt *replaced* dates + scan proof, inspections and notes are merged by id (newest wins; Techs can't change completed inspections except resolving deficiencies), new notes are stamped with the writer's real name/id, and only the author or God can delete a note. Anything else is quietly put back to the server copy – the app shows "Some edits to AHU-1 need God – they were undone. Your maintenance and notes were saved.".
* **Offline**: Techs' queued maintenance and notes still sync later; a stale copy can't wipe newer notes/inspections because of the id merge. Deletions travel as tombstones (`deletedIds`).
* **Per-site procedures** live in the site record (`sites.data.inspTpl`): project menu → *📋 Maintenance procedures (this site)*.
* **Demo**: `?demo=1` has a *View as God / Admin / Tech* switcher in the yellow banner.
* Edge Function `manage-users` v4: Admins can only create Techs; new `unassign` action removes a Tech from an Admin's site.

## Accounts, roles & team sync (v2.0.0)

Backend: **Supabase** project `asset-tagger` (ref `xqbptmdhppabqdoyhpdh`, region us-east-1, Free plan).
The browser only contains the *publishable* key (public by design – Row Level Security protects the data). The service-role key lives only inside the Supabase Edge Function and is never in this repo or the app.

| Role | Can do |
|---|---|
| **God** (setup) | Everything – see the v2.2 table above. |
| **Admin** (site manager) | Their assigned sites: add/remove Techs, maintenance procedures, maintenance and notes (v2.2: no longer edits/deletes equipment). |
| **Tech** (stored as `user`) | Their assigned sites: maintenance + notes (v2.2). |

* **Sign in**: email + password (supabase-js vendored at `vendor/supabase.js`, cached offline). *Forgot password* emails a reset link. There is no sign-up button; any account that somehow self-registers gets role User with **no sites** = sees nothing.
* **Inviting**: God → *Users & roles*, Admin → *Team*. Enter email (+ optional name, role, site). Leave the password blank to send an invite email (they choose a password), or type a temporary password to create the account without email. Implemented by the Edge Function `manage-users` (`supabase/functions/manage-users`), which checks the caller's role server-side.
* **Sync**: IndexedDB is still the working copy (per signed-in account), so everything works with no signal. Each local change goes into an outbox and is pushed when online (on change, on reconnect, every 2 min, when the app comes to the foreground), then everything the account can see is pulled. **Conflicts: last write wins per record** (a whole asset including its parts and inspections). Changes rejected by the server (no permission) are dropped and the server copy is restored. The top-right avatar shows sync status (✓ synced · ↑n pending · ⏸ offline · ! problem).
* **Photos** go to the private Storage bucket `photos` at `<site>/<asset>/<photo>`; access follows the site assignment.
* **Import my existing data** (God only since v2.2, Settings or account menu): pick a v1 backup `.json`, or on the same phone/browser use the old version's data directly; choose the target site per project (God can also create a new site). IDs are kept, so re-importing the same backup doesn't duplicate.
* **Old single-device mode**: the pre-v2 local data is never touched or deleted. `?local=1` opens the old no-account mode on that data (used by the regression tests).
* **Demo** (`?demo=1`) stays 100% local: no login, sample data, nothing uploaded.
* Sign out clears this device's cached copy (warns if changes haven't synced yet).

### Database (see `supabase/migrations/`)
`profiles` (id → auth.users, email, full_name, role god|admin|user) · `sites` (= projects; `data` jsonb holds the app's project object) · `site_admins`, `site_members` (assignments) · `assets` (`site_id`, tag, type, `data` jsonb = the full app asset incl. `parts[]`, `inspections[]`) · `parts`, `inspections`, `inspection_items` (query/report copies kept in sync by trigger from `assets.data`; read-only for clients) · `checklist_templates` (type → template) · `photos` (metadata; files in Storage). RLS is on for every table, using `private.*` security-definer helpers (`is_god`, `can_admin_site`, `can_access_site`) in a schema that is not exposed through the API. A trigger stops anyone but God from changing roles.

### Limitations (v2.0)
* Last-write-wins per record for God; for Admins/Techs the server merges field by field (v2.2). Merges use each change's `updatedAt`, so a phone with a badly wrong clock can lose a tie.
* Every sync pulls all visible records (fine for hundreds/low thousands of assets; would need incremental sync for much more).
* Supabase Free plan: built-in email is rate-limited (a few emails per hour) – use temporary passwords when adding many people at once, or add your own SMTP in the dashboard. Free projects pause after ~1 week with no activity (restore from the dashboard).
* Admins can see the list of all non-God accounts (name/email) so they can add existing people to their sites.
* All-sites checklist templates are shared by everyone and edited by God; Admins override per site (v2.2).

## Demo mode & showcase (v1.4.0, expanded)
- `/demo/` is a static showcase / landing page (no JavaScript). It lists every built-in equipment type (with typical service life and the default inspection checklist) and the deliverables you can hand a customer: QR labels, a full asset registry, age and replacement planning, filter and belt parts lists, system and power mapping, inspections, role-based access, and Excel export. The app's service worker deliberately passes `/demo/` requests to the network,
  so the page is never replaced by the app shell.
- Opening the app with `?demo=1` starts **demo mode**: a separate IndexedDB database (`asset-tagger-demo`) and separate `demo:`-prefixed
  storage keys, preloaded with a fictional "Sample Medical Office Building" (chiller plant, boiler, 3 AHUs, 15 VAVs, exhaust fans, RTU,
  filters & belts with items due next month and one overdue, power panels MDP / 4HA / 2A3) and a small sample school project.
  Dates are generated relative to today so the reminders and ages always look current.
- A yellow **Demo mode – sample data** banner shows **Reset demo** (restores the sample data) and **Exit demo** (back to the normal app).
  A user's real data in the normal `asset-tagger` database is never read or changed in demo mode.

## Features
- **Projects / job sites** with client, address and notes. Home screen shows progress (commissioned %) and open issues.
- **Asset records**: tag, equipment type, manufacturer, model, serial, capacity/size, building, floor, room/location,
  area served, install/mfr year, install date, **age** (auto), **life expectancy** (type defaults), **remaining life** (auto),
  status (Not started / Installed / Started up / Commissioned / Issue), notes, nameplate photos
  taken with the phone camera (resized to about 1600 px JPEG to save space).
- **Fast field entry**: equipment type is guessed from the tag prefix (AHU-, RTU-, CH-, B-, P-/CHWP-, VAV-, FCU-, EF-, CT-, HX-, VRF-),
  "Save & next" opens a new asset with the next tag number (VAV-2-01 → VAV-2-02) and the same type, manufacturer, model, building and floor,
  plus the same Fed from, Controlled by, power panel and voltage (not the breaker number). Duplicate does the same.
  Autocomplete suggests manufacturer, building, floor, room and area-served values already used. One-tap status change on the asset page.
- **Scan QR codes and barcodes** (QR, Data Matrix, Code 128/39/93, EAN/UPC, ITF, PDF417…) with html5-qrcode.
  If the tag is found, the asset opens. If not, a new asset form opens with the tag filled in. You can also scan from a photo
  or type the tag. The scan button next to the Tag field scans a code straight into it.
- **Printable QR labels** in 2×1", 3×1.5" and 4×2" sizes, showing tag, type, location and project. Print or save as PDF.
  The QR holds the plain tag (works with any scanner). When the app is hosted on https there is also a "link" option,
  so the phone's normal camera opens the asset in the app (`#/find?tag=…`).
- **Search and filter** by status (chips with counts), type, building and floor, plus free-text search (tag, model, serial, room, notes…).
  Sort by tag (natural order), type, location, status or recently updated.
- **Export** to Excel (.xlsx with an Assets sheet, a Parts sheet (one row per filter/belt with next due date) and a Summary sheet of counts by status and type, with auto-filter) or CSV.
  On phones that support it, a Share… button sends the file to email, Teams, Drive and other apps.
- **Import** an equipment schedule from .xlsx or .csv. Headers are matched loosely (Tag/Mark, Mfr/Make, S/N, Bldg, Level, Serves, Cx Status…).
  A row with an existing tag updates that asset, and blank cells don't overwrite existing values. A blank template is included.
- **Filters & belts**: each asset can list the filters, belts and other wear parts it takes (size / part #, qty, replacement
  frequency: monthly, every 2 months, quarterly, every 4 months, semi-annual, annual or custom months), last replaced date and
  next due date (last replaced + frequency, or entered by hand when the last date is unknown). "Mark replaced today" rolls it forward.
- **Parts due list** per project (and across all projects): pick a service month (defaults to next month) to see every filter/belt
  due that month grouped by equipment, overdue items highlighted, plus consolidated **order totals** (e.g. 10 × 20x25x2 MERV 13, 2 × BX55).
  **Email this list** opens the phone's mail app with the To (project "Parts order email(s)"), subject and a plain-text body
  (totals first, then per-equipment breakdown) filled in. Also: Share text, Copy, Download Excel, Share Excel (to attach the file).
  The home screen shows a reminder banner the month before parts are due.
- **Relationships & power** (what feeds / controls / powers each unit): on the asset form, *Relationships / power* has
  **Fed from / served by** (pick a tag from the project or type one that isn't tagged yet; more than one allowed, e.g. a pump fed from CH-1 and B-1),
  **Controlled by** (free text: DDC panel, thermostat, VFD…), **Power panel** (e.g. 2A3), **Breaker / circuit #** (e.g. 14,16,18),
  **Voltage / phase** and **Disconnect location**. The asset page shows *Fed from* (tap to open it), *Feeds (N)* (every unit that lists this one,
  e.g. "AHU-1 feeds 12 VAVs"), the upstream system path (CH-1 › AHU-1 › VAV-1-2), *Controlled by* and *Power* (Panel 2A3 · Ckt 14,16,18 · 480V/3ph).
  "+ Add unit fed from AHU-1" starts a new asset already linked. Renaming a tag updates the Fed from / Controlled by references that pointed at it.
- **System tree** per project (AHU-1 › VAV-1-1, VAV-1-2…; a unit with two sources shows under both; unlinked units listed separately) and
  **By panel** view (equipment grouped by electrical panel, sorted by circuit, printable) for shutdowns / LOTO planning.
  Search finds assets by panel ("2A3" or "panel 2A3") and by fed-from tag; the list can be filtered by power panel and by fed-from unit.
  Export adds columns *Fed From, Feeds* (computed)*, Controlled By, Power Panel, Breaker/Circuit, Voltage/Phase, Disconnect Location*; import matches
  them loosely (Fed By, Served By, Panel, Ckt #, Circuit, Volts, Disconnect…). Older data and backups keep working (fields are simply blank).
- **Inspection checklists** (v1.5.0): each equipment type has a default inspection / PM checklist (AHU: filters, belts & tension,
  bearings, coils, drain pan & condensate, dampers & actuators, fan motor amps, controls / sensors, noise & vibration…; matching lists for
  RTU, chiller, boiler, pump, VAV, FCU, exhaust fan, cooling tower, heat exchanger, VRF and Other). *Settings → Inspection checklists* edits
  them (add / remove / reorder, required or optional, ask for a reading with a unit, default interval); *Checklist & schedule* on an asset
  sets that unit's interval and adds extra items for it only. **Start inspection** copies the checklist into a draft (date, inspector name
  remembered from last time). Each item is **Done / N/A / Fail**, with a reading where configured, a note, and photos on failures. Drafts save
  as you go; **Complete** is blocked (with a list of what's left) until every required item is Done, N/A, or Fail with a note. Sign-off asks
  for the inspector name and an optional finger signature. Result: *Passed* or *Passed with deficiencies*; deficiencies can be marked resolved.
  Asset detail shows last inspection, next due and history; the list shows the last result. Per-project **Inspections** screen: overdue,
  due this month / next month, in progress, open deficiencies, completed this month, never inspected. Printable report (print / Save as PDF),
  plus Share / Copy / mailto text summary. Excel export adds *Inspections* (one row per inspection) and *Inspection Items* (one row per item)
  sheets; backups include inspections, item photos and edited templates. Stored on the asset record (`inspections`, `inspFreq`, `inspExtra`),
  so older data and backups load unchanged. Inspections are not imported from spreadsheets.
- **Backup / restore** of all projects, assets and photos as a single .json file.
- **Installable PWA**: a service worker caches everything, so the app opens and works with no signal after the first visit.

## Files
```
index.html             company homepage (/)
home.css, home.js      homepage styles and the redirect script (sends demo / auth / label links to /app/)
sw.js                  retired root service worker (clears old caches, unregisters)
favicon.ico, robots.txt, sitemap.xml
assets/, media/        homepage images (equipment photos, sign-off screenshot) and the demo video + poster
app/index.html         app shell (served at /app/)
app/app.js             all app logic (vanilla JS)
app/styles.css         styles (large touch targets, dark-mode aware, print styles for labels)
app/sw.js              app service worker (offline cache, scope /app/). Bump CACHE on every release
app/manifest.webmanifest  PWA manifest
icons/                 app icons (shared by the homepage, app and showcase)
demo/                  static showcase page
app/vendor/            html5-qrcode 2.3.8, qrcode-generator 1.4.4, SheetJS xlsx 0.20.3 (bundled locally, so no CDN is needed offline)
samples/               sample import CSV, sample export xlsx, sample label PDFs, headless end-to-end test script
screenshots/           mobile screenshots (390×844)
```

## Run locally
```
cd asset-tagger && python3 -m http.server 8080
# open http://localhost:8080
```
Camera live-scanning and offline install need **https** (or localhost). On plain http over a LAN IP, the app still works
but uses "Scan from photo" or typed tags instead of the live camera.

## Hosting (free, static, https)
Any static host works. Upload the folder contents as-is.
1. **GitHub Pages** (recommended): create a repo, upload these files, then Settings → Pages → deploy from branch `main` / root.
   You get `https://<user>.github.io/<repo>/`. A repo named `<user>.github.io` is served at the root automatically.
2. **Cloudflare Pages**: Workers & Pages → Create → Pages → "Upload assets" → drag the folder or zip. Free account needed.
3. **Netlify Drop**: drag the folder onto app.netlify.com/drop. Without an account the site is temporary
   (password-protected and deleted after 1 hour unless claimed), so sign in or claim it to keep it.

## Data notes / limitations
- "Email this list" uses a `mailto:` link, so the app can't send email by itself or attach files:
  it opens your mail app ready to send. Very long lists are shortened in the email (totals first) – attach the Excel instead.
- Signed in (v2), data is in Supabase and cached on the phone; only changes that haven't synced yet are at risk if the browser's storage is cleared.
  In `?local=1` mode data lives only in that browser – back up regularly.
- Relationships are stored by tag within a project. Deleting an asset leaves other units pointing at its tag (shown as "not tagged yet");
  tags renamed by a spreadsheet import (rather than in the app) are not re-pointed. The panel view is a planning aid: always verify in the field before LOTO.
- Spreadsheet exports don't include photos (they show a photo count). The JSON backup does include them.
- Inspection templates are kept per device (in the browser, and in backup files); there's no shared template library between devices.
- The inspection signature is a finger drawing saved with the record – it is not a certified e-signature.
- When the app is updated, the new version loads on the second launch (stale-while-revalidate cache).
  Bump `CACHE` in app/sw.js with each release.
