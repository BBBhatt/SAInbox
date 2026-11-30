# SAInbox

A self-hosted **mail system** for multiple hosted domains, built as ASP.NET **Web Forms** on
**.NET Framework 4.5** (Visual Studio 2015), backed by **SQL Server 2019 Express**, deployed on
**local IIS**.

It does two things:

1. **Collects** mail from your hosting providers over **POP3 or IMAP** (both written from scratch,
   no third-party mail library) into a store you control.
2. **Presents** that mail in a browser with a full client experience: folders, rich-text
   composing, attachments, contacts, signatures.

Storage is dual by design: every message lives in **SQL Server** *and* as a real **.eml file on
disk**, and the admin decides when the database copy is released to keep the Express 10 GB limit
under control.

---

## Main features

Built for **local domains** — one installation serves every domain you host, with one admin and
many users, all on hardware you own. It is most useful as an **internal email system** — for
schools, colleges, hospitals, clinics, panchayat offices, libraries and small offices whose mail
is mostly internal: every department, staff room, ward or branch gets its own mailbox on the
organization's own domain, and every stored message stays on the organization's own server:

* **Multiple local domains, one admin.** Register any number of domains in **Admin → Domains**;
  each domain stores its own provider link (POP3/IMAP host, port, encryption) and defaults.
  Users of one domain never see the mail of another.
* **One mailbox per user, per domain** (`user1@domain1.com`). A user is a mailbox, always
  one-to-one — each account has its own folders, contacts, signature and duplicate policy.
* **Internal communication ready.** Every class, department, ward or office can have an address
  on the organization's own domain (`principal@school.edu`, `accounts@hospital.org`,
  `secy.panchayat@block.gov.in`), with contacts, signatures and folders per user — everything a
  school, college, hospital or panchayat office needs for day-to-day internal mail, on hardware
  it already owns.
* **Your data stays on your server.** Every message is stored twice — as a complete RFC 822
  `.eml` file on local disk or a network path, and in your own SQL Server database. Nothing is
  held by a third party.
* **Scheduled, unattended collection.** Task Scheduler calls a protected URL; new mail is pulled
  for every active account and the outbound queue is sent automatically.
* **Full web client.** Folders (INBOX, Sent, Drafts, Trash, Junk), rich-text composing with
  attachments, drafts, reply/forward, signatures, contacts with auto-complete.
* **Duplicate handling.** Providers often deliver the same mail several times; each user can
  skip, keep or flag duplicates, and a **Scan** reports them before anything is imported.
* **Database created by the application.** `/Setup.aspx` builds the database, login, rights,
  tables, indexes, views and procedures in one pass — no SSMS step required.
* **Charts and dashboards** for every user and for the admin, with per-domain and per-user
  breakdowns.
* **Four themes and typography controls** (Light, Dark, Ocean, Sand), remembered per user.

## Who runs this

SAInbox is software for a server that **you** own and control. It is not a hosted service.
The licence buys the software, the database scripts and the documentation; everything else is
the customer's side of the arrangement, and an installation cannot begin until each line is true:

| Prerequisite | Who provides it |
|---|---|
| The Windows server, switched on and reachable | Customer |
| Windows, IIS and the ASP.NET 4.5 features | Customer |
| SQL Server 2014 or 2019 Express, mixed-mode authentication | Customer |
| A working provider mailbox with its POP3/IMAP and SMTP settings | Customer |
| Disk space, and a backup that has been restored once | Customer |
| **A technical person who can install, configure and maintain it** | Customer |
| The software, the scripts, the guide and the licence key | Us |

**A technical person at the customer's end is required, not optional.** Somebody there must be
able to install IIS and SQL Server, run a database script, read an event log and edit a
configuration file - themselves, or through a consultant they have arranged.

We do not install the software on the customer's server, administer their Windows machine or
their SQL Server, or manage their network. Support covers the software itself; clause 4 of the
customer agreement states this in full.

## 0. Quick start (fresh machine, four steps)

```
1.  build\restore-packages.bat      restores EntityFramework 6.4.4 (downloads nuget.exe if needed)
2.  build\check-versions.bat        optional: prints the EF versions that matter
3.  open SAInbox.sln in VS 2015     Build -> Rebuild Solution
4.  point IIS at the SAInbox\SAInbox folder   (see section 7)
5.  build\set-connection.bat        tells the app which SQL login to use
    (or browse http://localhost/SAInbox/Setup.aspx and do it there)
```

Check **`VERSION.txt`** in the solution root first: if it does not say *build 23*, you are in an older
copy of the solution - delete the other folders (`... (2)`, `... (3)` ...) and work only from the one
that contains it. Most "it does not compile" reports are a stale folder plus an unrestored package.

Step 1 is not optional. Without `packages\EntityFramework.6.4.4` the projects either fail with
*"System.Data.Entity not found"* or quietly bind EntityFramework from the GAC and then fail at runtime
with *"manifest definition does not match the assembly reference"*.

---

## 1. Requirements → where they live

| Requirement | Implementation |
|---|---|
| One admin, many domains | `Domain` table + **Admin → Domains**. Each domain stores the provider host (the "link"); users add their own credentials. |
| Users are per domain (`user1@domain1.com`) | `AppUser` is one mailbox, one-to-one, always. No shared mailboxes. |
| Connect by link + username + password | Per-domain host defaults, optional per-user overrides, DPAPI-encrypted passwords. |
| Host delivers duplicate copies | SHA-256 content hash + Message-ID per user, with policy **Skip / Keep / Keep+flag**, plus a **Scan** button that reports duplicates before you import. |
| Contacts per user | `Contact` table + **Contacts** page, auto-complete in the composer. |
| Storage on local disk or network path | `MessageStore` writes `{root}\{domain}\{user}\{FOLDER}\{yyyy}\{MM}\{date-id-subject}.eml`; root is an admin setting, UNC allowed. |
| Importable in any client with attachments | Files are complete RFC 822 `.eml` - attachments are inside, nothing is stripped. |
| Both DB and disk, admin chooses | Storage modes **Mirror / Database only / Disk only**, plus age-based archiving and a 10 GB usage meter. |
| Rich composing, contacts, client-like UX | Hand-written contenteditable toolbar (no third-party editor), folders, drafts, reply/forward, attachments, signatures. |
| Creates the database on the target server | `/Setup.aspx`: setup account (`sa` / `dbcreator`) + application account → creates database, login, rights, tables, indexes, views, procedures. No SSMS step. |
| Encryption choice per connection | **None / SSL / STARTTLS**, per domain and per user, for the connection to your provider. |
| Password changes for users and admin | **My account** (self-service) and **Admin → Users** (reset, and the password is visible for support). |
| Charts + tabular dashboards for user and admin | Chart.js flow/folder/storage charts with the same figures as tables; admin gets per-domain and per-user breakdowns. |

---

## 2. Storage design

Every message is written twice when the mode is **Mirror** (the default):

* `EmailMessage.RawMime` - the complete message in the database (`varbinary(max)`).
* `{root}\{domain}\{user}\{FOLDER}\{yyyy}\{MM}\{yyyyMMdd-HHmmss}-{hash8}-{subject}.eml`

```
D:\MailStore\
  domain1.com\
    user1\
      INBOX\2026\11\20261113-093045-a1b2c3d4-Invoice-2026-0142.eml
      Sent\2026\11\...
      Drafts\   Trash\   Junk\
    user2\
  domain2.com\
    user2\
```

The database row is only an index: owner, folder, from/to, subject, size, content hash, flags,
and the relative path.

### Attachments

Attachments are never extracted to a side folder and never dropped - they stay inside the stored
MIME source, which is what makes the mail portable:

* **In the database copy** (`RawMime`) and **in the `.eml` file** the attachment is a base64 MIME
  part, so the two copies are identical and either one is complete.
* **Open the `.eml`** in Outlook, Thunderbird or Windows Mail and the attachments are there, with
  their original file names and types.
* **In the web reader** the attachments are parsed out of the stored copy and offered as downloads
  (`Services/Attachment.ashx`), and *Download .eml* gives the whole message.
* **Sending** from the composer builds the attachments as base64 parts (up to three files, 25 MB
  total), and the sent copy keeps them.
* **Archiving** only releases the database copy - the `.eml` still carries every attachment, and the
  reader keeps working because it falls back to the file. Reading works either way - database copy
  first, file second - so a message never disappears when one side is trimmed.

### SQL Server 2014 and 2019

Both are supported, and the same scripts and code work on either:

* `datetime2`, `varbinary(max)`, `SYSUTCDATETIME()`, `ALTER ROLE ... ADD MEMBER`, `HAS_PERMS_BY_NAME`
  and the recursive CTE in `usp_DashboardFlow` all exist in 2014.
* The views and procedures are **dropped and recreated** instead of using `CREATE OR ALTER`, which
  only exists from SQL Server 2016 SP1. That is the one thing that would have failed on 2014.
* EF 6.4.4 supports SQL Server 2005 and later, so the ORM is not a constraint either.

Nothing needs to be changed when you move the database from one to the other.

### First run - what gets created

### The SQL scripts in `Database\`

Three optional scripts, for when you prefer SSMS to the setup page:

| Script | What it does |
|---|---|
| `01-create-database.sql` | Creates the database and the `sainbox_app` SQL login with `db_owner`. No tables. |
| `02-app-pool-login.sql` | Creates a SQL login for the **IIS application pool identity** and makes it `db_owner`. Run this when the site says `Login failed for user 'IIS APPPOOL\<pool>'` - that error means `Web.config` is still using Windows authentication and the identity has no login. |
| `03-create-schema.sql` | Tables, indexes, the foreign key, 3 views, 5 stored procedures and the seed rows (`admin@example.com / Admin@123`). Column names, types and nullability match the EF model exactly; the view/procedure text is taken from the same source the application runs. |
| `04-sa-access.sql` | For teams that use `sa` for everything. `sa` is sysadmin, so nothing is granted - the script checks and fixes what actually blocks it: a disabled `sa` login, an instance in **Windows-authentication-only** mode (which no password can fix without a service restart), and a database owned by a stale account. Ends with a verification query. |
| `05-check-access.sql` | Read-only diagnosis: which instance you are on, whether SAInbox exists and is online, whether the app pool login exists, whether it is mapped to a user, and a decisive `EXECUTE AS LOGIN` test of whether it can open the database. |

Typical combinations:

* **Let the application do it** - `01`, then browse `/Setup.aspx`. (Or `02` if you keep Windows authentication.)
* **DBA does everything** - `01`, `02`, `03`, then just browse the site; no setup page needed.

`Database\README.txt` has the same list with verification queries.

### How the database gets created (the order of operations)

**You do not create the database by hand, and you do not have to touch SQL Server before deploying.**
The application creates it on the target server. The order is:

1. **Deploy the files to IIS** (section 7). There is no database yet - that is expected.
2. **Browse the site.** The first request tries to prepare the database, fails, and shows the banner
   *"Database problem"* with a link to `/Setup.aspx`.
3. **Open `/Setup.aspx`** and fill in two things:
   * **Setup account** - an account that may create databases: `sa`, or any login in `dbcreator`.
     This one is used once and is *not* stored.
   * **SAInbox account** - the login the site should run as from then on, e.g. `sainbox_app`
     (SQL authentication), or `IIS APPPOOL\SAInbox` (Windows). Tick *create this login if it does
     not exist* and it will be created and made `db_owner` for you. Tick *use the setup account for
     everything* if you just want one account on a test box.
4. **Test connection** - reports the server version, edition, the login it authenticated as, whether
   the database exists, whether that login may create databases, and whether the app login exists.
5. **Create database and finish** - in one pass it:
   * creates the database if it is missing (`CREATE DATABASE`);
   * creates the application login if asked (`CREATE LOGIN`), with its database user and `db_owner`;
   * writes the connection to `App_Data\connection.config` (password DPAPI-encrypted);
   * connects **as the application account** and builds the schema - tables, indexes, views, stored
     procedures - plus the seed users and the per-user folder tree;
   * clears the startup error so the banner goes away.
6. **Sign in** as `admin@example.com` / `Admin@123`.

Because step 5 connects with the application account to build the schema, a permission problem shows
up immediately instead of on the first page a user opens.

**If your DBA will not let the app create databases** (no `dbcreator`), there is a two-step path that
is still driven from the same page:

1. DBA runs `Database/01-create-database.sql` once on the SQL server - it creates the empty database
   and the `sainbox_app` login with `db_owner`, and creates no tables.
2. On `/Setup.aspx`, put the same server and database, use `sainbox_app` as both the setup and the
   application account, and press **Create database and finish**. The database already exists, so it
   only builds the schema.

The page is open while the database is unusable - there is no other way in - and requires an admin
sign-in once it works, so it cannot be used to repoint a live system anonymously. Delete
`App_Data\connection.config` to fall back to the `SAInboxDb` entry in Web.config.

Everything is repeatable: press **Admin → System → Prepare database** to re-run provisioning after an
upgrade.

| Object | How |
|---|---|
| Database | Created if missing, when the login has `dbcreator`; otherwise the tables are created inside an existing empty database. |
| Tables + indexes | EF Code First model: `Domain`, `AppUser`, `Contact`, `EmailMessage`, `AppSetting`, with the unique and lookup indexes. |
| Seed data | `admin@example.com` / `Admin@123`, `user1@example.com` / `User@123`, the default settings, one example domain. |
| Folder tree | `{storage}\{domain}\{user}\{INBOX,Sent,Drafts,Trash,Junk}` for every account. |
| Views | `vw_EmailMessageSummary`, `vw_UserStorage`, `vw_DomainFlow`. |
| Stored procedures | `usp_DashboardFlow`, `usp_QueueDepth`, `usp_ArchiveCandidates`, `usp_PurgeTrash`, `usp_DatabaseUsage`. |

Views and procedures use `CREATE OR ALTER`, so re-running never fails or drops anything. The
application keeps using EF for its own queries; these objects are there so a DBA, SSRS, Excel or
Power BI can read the mail store without touching the tables. Example:

```sql
EXEC dbo.usp_DashboardFlow @UserId = NULL, @Days = 30;
EXEC dbo.usp_ArchiveCandidates @Months = 2;
SELECT * FROM dbo.vw_UserStorage ORDER BY TotalMb DESC;
```

The **System** page shows how many views and procedures currently exist.

### Modes (Admin → Storage)

| Mode | Behaviour |
|---|---|
| **Mirror** | Both copies. Best safety, highest database growth. |
| **Database only** | Database only; no `.eml` written. Use the *Write missing disk copies* button before switching away. |
| **Disk only** | `.eml` only; the database keeps metadata. |

### Keeping under the 10 GB Express limit

`Storage.ArchiveAfterMonths` (default **2**, your example) drives the archive step:

* **Dry run** reports what would move, changes nothing.
* **Archive now** ensures the `.eml` exists on disk, then sets `RawMime = NULL` and
  `IsArchived = true`. The row, folder, flags and search metadata stay, so the web UI keeps
  working - only the database copy is released.
* The Storage page shows a live usage meter (warn at 70 %, red at 90 %) plus per-user counts and
  how many messages are already disk-only.
* The scheduled job can run the same archive - add `archive=1` to the Cron URL (see section 4).

---

## 3. Duplicate handling

The hosting provider often delivers the same mail several times. Detection uses:

* **SHA-256 content hash** of the message with volatile headers removed (`Received`, `X-*`,
  `Return-Path`, `Delivered-To`, `Authentication-Results`), so two deliveries still match.
* **Message-ID** as a secondary key.

Per-user policy (Admin → Users, or the user's own *My account*):

| Policy | Result |
|---|---|
| **Skip** (default) | Duplicate is not stored; the host copy is deleted when delete-after-download is on. |
| **Keep** | Everything is imported, no marking. |
| **Keep + flag** | Everything is imported and marked `IsDuplicate`, shown with a **dup** badge in lists. |

**Scan** (Admin → Users → *Scan*, or *Scan for duplicates* on the form) connects to the host,
reads the messages and reports: total on host, already stored here, repeated inside the host,
and how many are new - without importing or deleting anything. That is the "check whether
multiple mails exist in that external account" step before you link the account.

### Passwords and password storage

Every account - users and the admin - changes its own password on **My account**
(current + new + repeat, minimum 8 characters). The admin resets anyone's password in
**Admin → Users**; the password box there is "blank = keep", so typing a value resets it.
The same password authenticates the website, because every path goes through `PasswordService`.

**Storage is plain text by default, on purpose.** The admin needs to read a password for support
and audit, so `PasswordService` writes exactly what was typed and the Users grid shows it, as does
the account page for the user's own password. Be aware of what that means: the password is visible
in database backups (`.bak` files on the network), to anyone who opens SSMS with the app's login,
and in any future query log - and because these are the same credentials as your hosted mailboxes,
a leak reaches the hosting provider too. Restrict who can read the database and where backups are
kept.

The mode is one setting, changeable without code in **Admin → System → Password storage**:

| Mode | Behaviour |
|---|---|
| **Plain text** (default) | Stored as typed, readable everywhere. |
| **DPAPI encrypted** | Readable only by the app on this machine; the admin can still display it. |
| **PBKDF2 hashed** | Not readable by anyone, only verifiable. |

Switching does not break existing accounts: `PasswordService` recognises the format of each stored
value (`enc:` prefix, `iterations.salt.hash`, otherwise plain) when verifying.

---

## 4. Scheduled downloading

Fetching and sending do not need anybody to be logged in. Two parts make it unattended:

**The Cron URL.** `Services/Cron.ashx` runs one full pass and is protected by the API key:

```
curl "http://mailserver/SAInbox/Services/Cron.ashx?key=YOUR-KEY&fetch=1&queue=1"
```

It pulls new mail for every active account, sends the outbound queue, and answers with a one-line
summary (`inbound[...] queue[...]`), so you can see it in the task history. Add `archive=1` if you
want the scheduled job to release old database copies too, and `max=200` to raise the per-account
fetch limit.

**Task Scheduler.** Create a job (daily or hourly) running:

```bat
powershell -Command "Invoke-WebRequest 'http://mailserver/SAInbox/Services/Cron.ashx?key=YOUR-KEY&fetch=1&queue=1' -UseBasicParsing"
```

An ASP.NET timer inside IIS is not reliable by itself: by default the app pool idles after
20 minutes, and every recycle stops your timer. Task Scheduler keeps the pass running on a wall-clock
schedule regardless of what IIS does.

For manual use, **Fetch all users** on the admin dashboard and **Fetch** on the user screens run
the same pass on demand.

## 4b. Data access: everything through the .asmx services

The web application is being moved onto a service layer, so that **no page talks to the database**.
Three ASMX services under `Services/Api/` own every query:

| Service | Methods |
|---|---|
| `AuthService.asmx` | `Login` (issues a token), `ChangePassword`, `GetProfile` |
| `MailService.asmx` | `GetFolderCounts`, `ListMessages`, `GetMessage`, `SendMessage`, `SetFlag`, `MoveMessage` |
| `AdminService.asmx` | `GetDashboard`, `GetStorage`, `Provision`, `ArchiveNow` |

They return **DTOs only** (`Services/Api/Dto.cs`) - never an EF entity - so the XML is stable and has no
lazy-loading surprises. Every method except `Login` takes a token:

* `AuthService.Login(email, password)` returns `ApiResult.Token`, an HMAC-SHA256 signed string holding
  `userId|role|expiry`. Nothing is stored server-side, so the services survive an app-pool recycle.
* The key comes from `SAInbox.TokenKey` in Web.config - **change it on every install**.
* `MailService` only ever returns messages owned by the token's user; `AdminService` methods that
  change anything require the admin role.

Pages reach them through `Services/Api/ApiClient.cs`, which keeps the token in an HttpOnly cookie
(`eh_api`) and exposes one method per operation. The services are invoked in-process, which is the
fastest option when IIS and SQL Server are on the same network. For a split tier, generate proxies
once and swap the three fields inside `ApiClient` - the method signatures are identical:

```
wsdl.exe /out:ApiProxies.cs http://server/SAInbox/Services/Api/MailService.asmx?WSDL
```

You can also call the services from any other application; browse `/Services/Api/MailService.asmx`
for the auto-generated test page and the exact SOAP envelope.

**Migration status (build 20):** `Login` and `Logout` already go through `ApiClient`. The remaining
screens (Inbox, Message, Compose, Contacts, My account, the admin pages and the dashboards) still call
Core directly; they are unaffected by the change and keep working, but they are not yet on the service
layer. The service surface they need already exists for mail and dashboards, so migrating them is a
mechanical swap of their data calls for `ApiClient` calls.

---

## 4d. The mailbox screen

`Pages/Inbox.aspx` is a mailbox screen: folders on the left with unread/total counts, the
message list in the middle, and a reading pane that sits **either to the right of the list or below
it**. The two small buttons in the top-right switch between those layouts and the choice is stored
in the `eh_mail_view` cookie, so the first paint already matches.

The pane renders the body, the attachment links (through `Services/Attachment.ashx`) and the
Reply / Reply all / Forward / Open full message actions. Selecting a message marks it read.

Every page shows a **waiting overlay** while work is in progress - postbacks, form submits, AJAX
calls and link navigation - so a slow fetch no longer looks like a dead page.

### Delete on the external host

Per domain, and overridable per mailbox:

| Value | Behaviour |
|---|---|
| 0 | Keep everything on the host |
| 1 | Delete after download, as soon as the copy is stored here |
| 2 | Delete after N days, judged by the message's own `Date` header |

Set the domain default on **Admin -> Domains**, override it on **My account**. Existing databases
need `Database\06-delete-policy.sql` once.

---

## 4c. Themes, typography and motion

Four themes, switched instantly from the swatches in the top bar (no reload): **Light**, **Dark**,
**Ocean** and **Sand**, plus typography controls next to them - font family (Segoe UI, Inter, Georgia,
Verdana, Monospace) and text size (A- / A / A+ / A++). Both are cookies applied to `<html>` as
`data-theme`, `data-font` and `data-size`, set by a script at the top of `<head>` so the first paint is
already correct. All colours live in `Content/themes.css`; `Site.css` contains none, and a bridge block
maps the theme into Bootstrap's `--bs-*` variables so its components follow too. The choice is remembered in a cookie, so the server renders the right theme on
the first paint rather than flashing the wrong one.

* `Content/themes.css` holds every colour as a CSS variable under `[data-theme="..."]`; `Site.Master`
  puts the attribute on `<html>`. Adding a fifth theme is a new block of variables plus one swatch.
* Typography: Inter (Google Fonts, falling back to Segoe UI / system stack), tabular numerals in tables
  and counters so figures line up, tighter heading tracking, a small uppercase label style.
* Motion: content rises in on load, panels lift on hover, rows highlight, buttons depress - all
  short and eased. `prefers-reduced-motion` disables every animation for users who ask for that.

---

## 5. Dashboards

Both dashboards are charts **and** the same numbers as tables, so the page is still readable if a
browser cannot reach the CDN.

### User dashboard (`Default.aspx`)

* Four counters: unread inbox, sent, drafts, flagged - kept current from the same JSON feed.
* **Email flow, last 14 days** - line chart, received vs sent.
* **Messages per folder** - doughnut (Inbox / Sent / Drafts / Trash).
* **Storage** - bar chart, megabytes in the database vs on disk.
* **Daily numbers** table (day, received, sent, total).
* **Mailbox totals** table: inbox, unread, sent, drafts, trash, duplicates, disk-only, total size.
* Latest messages list with the folder and sender.
* *Refresh charts* re-reads the feed without a postback.

A normal user only ever receives their own numbers - the endpoint resolves the account from the
auth cookie and ignores any other id.

### Admin overview (`Pages/Admin/Dashboard.aspx`, sidebar: Administration → Overview)

* Counters: active domains, active users, queued, failed, total messages, rows stored on disk only.
* **System mail flow, last 14 days** - line chart.
* **Top mailboxes by volume** - doughnut of the eight busiest accounts.
* **Received vs sent per domain** - horizontal bar chart, one pair per domain.
* **Database usage** meter against the 10 GB Express limit, plus received / sent / duplicates totals
  and stored size in the database vs on disk.
* **Per domain** table: users, received, sent, stored size.
* **Per user** table: inbox, unread, sent, total, stored, disk-only, last fetch - filterable.
* **Daily numbers** table.
* *Send queue* and *Fetch all users* run the same operations as before, then refresh the page.

### How the numbers are produced

`Services/Dashboard.ashx` returns JSON built by one `DashboardSnapshot.Build()` pass in
`SAInbox.Core`, and the pages bind their tables from that same snapshot - so a chart and the table
under it can never disagree. Scope comes from the caller: `?scope=admin` is honoured only for an
admin account, everything else is scoped to the signed-in mailbox. The feed is not cached, so a
*Refresh charts* click shows the current state.

Chart.js 4.4.1 loads from jsDelivr with a local fallback (`Scripts/chart.umd.min.js`, same pattern as
jQuery and Bootstrap - see `Scripts/README.txt`). All drawing happens in the browser; no message
data leaves the server.

---


## 6. Deploy to local IIS

You do **not** have to publish. Both ways work, and the quick way is the one you already use.

### A. Point IIS at the project folder (the quick way)

This is fine for an internal tool, and it is what most VS 2015 setups do:

1. **Build the solution first** (Debug or Release). This is the only step people forget: IIS serves
   `bin\SAInbox.dll`, so without a build you get *"Could not load type"* or parser errors. Building
   the solution also copies `SAInbox.Core.dll` and `EntityFramework.dll` into `SAInbox\bin`.
2. IIS Manager → **Application Pools** → **Add Application Pool**: name `SAInbox`, .NET CLR version
   **v4.0**, Managed pipeline **Integrated**.
3. Right-click **Sites → Default Web Site → Add Application**: alias `SAInbox`, physical path =
   `...\SAInbox-AspNet45-WebForms\SAInbox\SAInbox` (the **web project** folder, the one with
   `Web.config` in it), application pool `SAInbox`.
4. Give the app pool identity permissions on that folder:
   ```
   icacls "C:\path\to\SAInbox\SAInbox" /grant "IIS APPPOOL\SAInbox:(OI)(CI)RX" /T
   icacls "C:\path\to\SAInbox\SAInbox\App_Data" /grant "IIS APPPOOL\SAInbox:(OI)(CI)M" /T
   ```
   Read on the site, **Modify on `App_Data`** (the setup page writes `connection.config` there, and
   the default mail store lives in `App_Data\Mail`).
5. Browse `http://localhost/SAInbox/Setup.aspx` and create the database.

Two things to be careful about with this approach:

* Point IIS at the **web project folder**, never at the solution root. The root contains
  `SAInbox.Core\*.cs` and the `.csproj` files; IIS normally refuses to serve `.cs`, but there is no
  reason to expose source code, and one misconfigured handler mapping is all it takes.
* The folder is your working copy, so a rebuild while users are connected recycles the app pool.
  That is harmless, just visible.


### Either way

3. **Deploy first, create the database afterwards** - the setup page needs the site running.
4. Database access: the `/Setup.aspx` page creates the login and its rights for you. If you prefer
   SQL authentication (recommended when SQL Server is on another machine), just type the SQL login
   there. Windows authentication needs `IIS APPPOOL\SAInbox` to have a SQL login - the setup page
   can create that too if the setup account may create logins.
5. Storage permissions: the app pool identity needs read/write on the storage root
   (e.g. `D:\MailStore` or `\\fileserver\mail`). Test it with **Admin → Storage → Test path**.
6. Open **Admin → System** to confirm database, login and schema, then **Admin → Storage** to set the
   path and archive window.
7. Change the seeded passwords, set `SAInbox.ApiKey` in Web.config, and put the site behind HTTPS.
   Decide the password storage mode on **Admin → System** (section 3) and restrict database backup
   access accordingly.

### Troubleshooting

| Symptom | Cause |
|---|---|
| "Could not load type ... Global" or a parser error | No `bin` folder - build the solution first, and check you pointed at the web project folder. |
| HTTP 500.19 config error | App pool is Classic, or the **ASP.NET 4.5** feature is not installed (Server Manager → Add Roles → Web Server → Application Development). |
| HTTP 500.21 "handler not recognized" | The ASP.NET 4.0 handler mapping is missing: `%windir%\Microsoft.NET\Framework\v4.0.30319\aspnet_regiis.exe -i` (or enable ASP.NET 4.5 in Windows Features). |
| Setup page: "cannot write connection file" | No Modify right on `App_Data` for the app pool identity. |
| Setup page: "login failed for user 'IIS APPPOOL\SAInbox'" | You chose Windows authentication but that identity has no SQL login - use SQL authentication instead, or let the setup page create the login. |
| Parser error: `Repeater does not have a public property named 'EmptyDataTemplate'` | Fixed in build 23. `Repeater` never had that property - only `GridView` and `ListView` do. The empty-state text is written in code now (`SecurePage.Bind`). |

---


## 7. Known limitations

1. **No OAuth2** (Microsoft 365 / Gmail) - SMTP AUTH or app passwords only.
2. **No shared mailboxes** - one user per address, by design.
3. **No server-side mail rules** (filters, auto-reply) yet.
4. **Not an MTA** - it does not accept inbound mail from the internet on port 25. Mail arrives
   through your hosting provider and is pulled in.
5. **Attachment limit** 25 MB per message in the web composer (configurable via
   `Mail.MaxMessageMb`).

---

## 8. Seeded logins

| User | Password | Role |
|---|---|---|
| `admin@example.com` | `Admin@123` | Admin - every domain, every user, storage, system |
| `user1@example.com` | `User@123` | User - own mailbox only |

Change both before the system goes live.
