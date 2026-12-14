# SAInbox

**A self-hosted mail server for schools, colleges, hospitals and small organisations.**
It runs on a Windows server you already own: internal mail never leaves the building, it
keeps working when the internet line is down, and there is no monthly charge per mailbox.

Website: **https://sainbox.in/**  ·  Documentation and licences: **info@sainbox.in**

This repository holds the **documentation and operations toolkit** for the system — the
health check, the weekly checklist and the outage runbook. The installer and the database
scripts are supplied under licence, not published here.

- [Health check for Windows](check/Check-MailServerHealth.ps1) — one command: service, ports, database, disk, log
- [Weekly and monthly checklist](docs/mail-server-checklist.md)
- [What to do when mail stops](docs/outage-runbook.md)

---


# SAInbox operations toolkit

Small, safe scripts for the person who has to keep a **self-hosted mail server on Windows**
alive: is the service running, are the ports listening, is the database reachable, is the
disk filling up, and what does the log say when something stops.

Written for SAInbox, a self-hosted mail server for schools, colleges, hospitals and small
organisations — <https://sainbox.in/> — but most of it applies to any Windows mail server.

## What is in here

| file | what it does |
|---|---|
| `check/Check-MailServerHealth.ps1` | one command that checks the service, the three mail ports, the database, disk space and the last lines of the log — and prints PASS / FAIL for each |
| `docs/mail-server-checklist.md` | the weekly and monthly checks, on one page, for the person who inherited the server |
| `docs/outage-runbook.md` | what to do, in order, when mail stops arriving |

## Requirements

* Windows Server 2012 R2 or later, Windows PowerShell 5.1 (already installed)
* SQL Server reachable with a login that can read `sys.databases`
* No modules to install, no internet access needed

## Use

```powershell
# from an administrator PowerShell prompt
.\check\Check-MailServerHealth.ps1 `
    -ServiceName SAInboxMailServer `
    -LogPath     C:\Services\SAInbox.MailServer\SAInbox.MailServer.log `
    -DataDrive   E: `
    -SqlServer   '.\SQLEXPRESS' -Database EmailHub -SqlUser sa -SqlPassword 'your-password'
```

Output:

```
PASS  service SAInboxMailServer            running
PASS  port 110 (POP3)                      listening
PASS  port 143 (IMAP)                      listening
PASS  port 587 (SMTP)                      listening
PASS  database EmailHub                    reachable, 2.1 GB, 34% of the 10 GB Express limit
PASS  drive E:                             412 GB free of 500 GB
WARN  log                                  3 errors in the last 200 lines
```

Exit code is `0` when everything passes and `1` when anything fails, so it can be run from
Task Scheduler and mailed to you nightly.

## Why it exists

A mail server fails quietly. The service stops at 02:10, nobody notices until a teacher says
"my mail is not coming". One command, once a night, turns that into an email at 06:00.

## Licence

MIT. Use it, change it, ship it inside your own product.
