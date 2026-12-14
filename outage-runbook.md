# When mail stops

Work down the list. Do not skip; each step rules out the one below it.

## 1. Is it one person, or everybody?

| what you see | what it means |
|---|---|
| one person cannot send | their client settings, or their mailbox |
| everybody in one domain | that domain's provider, or the fetch schedule |
| everybody, all domains | the server |

## 2. Is the service running?

```powershell
sc query SAInboxMailServer
Get-Service SAInboxMailServer | Select-Object Status, StartType
```

Not running? Start it and read the log immediately:

```powershell
sc start SAInboxMailServer
Get-Content C:\Services\SAInbox.MailServer\SAInbox.MailServer.log -Tail 50
```

The first line of the log is almost always the answer.

| in the log | the fix |
|---|---|
| `Login failed for user` | the connection string password is wrong |
| `Cannot open database` | the database is offline, or the setup scripts were never run |
| `Only one usage of each socket address` | something else holds port 110, 143 or 587 — usually IIS SMTP |
| `Could not load file or assembly` | a file is missing; install the service again |

## 3. Are the ports open?

```powershell
netstat -an | findstr ":110 :143 :587"
```

Nothing listening, but the service is running? A firewall rule changed, or the listener was
switched off in **Admin > Mail service**.

## 4. Is the disk full?

```powershell
Get-PSDrive E
```

A full disk stops the database first, then the service. Free space, then start the service.

## 5. Is the database reachable?

```powershell
sqlcmd -S .\SQLEXPRESS -U sa -P <password> -Q "SELECT COUNT(*) FROM EmailHub.dbo.EmailMessage"
```

If this fails, nothing above it matters.

## 6. Is the outside world the problem?

- Can the server reach the internet? `ping 8.8.8.8`
- Is the provider's mailbox over quota?
- Has the hosting provider blocked the IP for too many connections?

## 7. When it is back

- [ ] Send a test message from outside, and one from inside
- [ ] Check the queue is empty
- [ ] Write down what happened, in one paragraph, in the server folder
- [ ] If the same thing happened before, fix the cause, not the symptom
