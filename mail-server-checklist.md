# Mail server checklist

For the person who inherited a mail server and was told "it just runs". Print it, tick it,
keep it in the server folder.

## Every day, two minutes

- [ ] The service is running: `sc query SAInboxMailServer` says `RUNNING`
- [ ] Mail is arriving: send yourself one message from outside
- [ ] The dashboard shows no red alerts
- [ ] The disk that holds the mail has free space

Or run one command and read the result:

```powershell
.\check\Check-MailServerHealth.ps1 -ServiceName SAInboxMailServer -DataDrive E: `
    -SqlServer '.\SQLEXPRESS' -Database EmailHub -SqlUser sa -SqlPassword '...'
```

## Every week

- [ ] The database backup ran, and the file's date is this week
- [ ] The mail folder was copied off the server
- [ ] The log has no new errors
- [ ] Junk is emptying on its own
- [ ] A restore has been tested at least once this quarter

## Every month

- [ ] Windows updates applied, and the server restarted
- [ ] Disk growth compared with last month
- [ ] Mailboxes that are no longer needed, removed or archived
- [ ] The certificate on the TLS ports expires in more than 30 days
- [ ] The licence expiry date is more than 30 days away

## Every quarter

- [ ] Restore the database and the mail folder into a test folder, and open one message
- [ ] Change the `sa` password, and update it in `connection.config` and the service config
- [ ] Review who has administrator rights in the application
- [ ] Check the firewall rules are still the ones you set

## The four numbers worth writing down

| date | database size | disk free | messages | mailboxes |
|---|---|---|---|---|
|  |  |  |  |  |
|  |  |  |  |  |
|  |  |  |  |  |

A number that doubles in a month is the warning you get before the disk fills.

## Why this list exists

A mail server does not fail loudly. It fills a disk, or a certificate expires, or a backup
stops running, and nobody notices for three weeks. Each line above is a failure that
actually happens, in the order it happens.
