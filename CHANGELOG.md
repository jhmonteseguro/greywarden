# Changelog

Notable changes to Greywarden. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
versions follow [Semantic Versioning](https://semver.org/). Releases are signed tags (SECURITY.md, Verifying
releases).

## [Unreleased]

### Fixed

- A release that changes only PHP code left every page answering *502 Bad Gateway* after `scripts/deploy.sh`: the
  php container came back on a new address and nginx, which was not restarted, kept the old one. nginx now looks
  php up as it goes. Seen deploying 0.22.1-beta; if it happens on an older release, `docker compose restart nginx`.

## [0.22.1-beta] - 2026-12-09

### Fixed

- Management reports: creating a report for a preset period such as *Last quarter* stopped in the browser with
  *From cannot be blank*. The custom dates are now only asked for with *Custom dates (below)*.

## [0.22.0-beta] - 2026-11-30

The first beta: the features are settled for now and releases focus on fixes. No migrations.

### Changed

- `make restore` (now `scripts/restore.sh`) also restores the files from the same backup: attachments, the logo and
  the sign-in secrets key (`attachments-<time>.tar.gz` next to the dump). Before, only the database came back and
  the files needed a separate `tar -xzf`; a database restored without its key leaves authenticator app codes
  unusable. It asks before restoring (`--yes` skips the question), refuses an archive with paths outside
  `storage/attachments`, `storage/branding` and `storage/keys`, keeps a different key already in place as
  `mfa.key.before-restore-<time>`, and `--no-files` restores the database only.
- README screenshots retaken on the current release, with new ones for My work, Actions, Threat Watch, threat
  actors, Cloud Inventory, edge findings, the Supplier Register, management reports and sign-in security.

### Fixed

- Threat Watch: the line under each story showed empty separators on wide screens (*3 sources · · CVE-…*,
  *BleepingComputer ·*).
- My work: the count at the top said *overdue* but included open incidents assigned to you; it now says *urgent*.
- Dashboard *Recent activity* now lists changes to controls, actions, suppliers and reports as well. It still leaves
  out what the scheduled pulls write (cloud assets, edge findings, Threat Watch).
- Scheduler: after a reboot of the host, the first edge pull and Threat Watch read were logged as errors
  (*Connection refused*), because Docker restarts the containers without waiting for the database. The scheduler now
  waits for the database (up to two minutes) before running jobs.
- My work: *Control tests overdue*, *Control tests due soon* and *Planned controls past their target date* linked
  to every control you own; they now open the Control Register filtered to the same controls.
- Tests: the passkey tests failed now and then (*Invalid Y-coordinate*). OpenSSL drops a key coordinate's leading
  zero bytes, about one key in 128, and the test authenticator sent it short; it now pads to 32 bytes as real
  authenticators do. Passkey sign-in itself was not affected.

## [0.21.0-alpha] - 2026-11-11

### Added

- **Cloudflare zone configuration and change detection**: the Cloudflare sync now reads each zone's DNS records
  (proxied or DNS only), SSL/TLS mode, minimum TLS version, Always Use HTTPS, HSTS, security level, DNSSEC, whether
  the zone is paused and whether the **Greywarden Blocklist** rule is enabled. Weak settings become findings (a
  DNS-only record, a paused zone or a disabled blocklist rule are high), zones with high findings appear under
  *Needs attention*, and each change between two syncs is written to the zone's History as *Configuration changed*
  (for example `www.example.com (CNAME)`: *Proxied* → *DNS only*). The scheduler container runs the sync every
  `CLOUDFLARE_SYNC_INTERVAL` minutes (default 15, `0` = off) when `CLOUDFLARE_API_TOKEN` is set. The token also
  needs **Zone Settings Read**, **DNS Read** and **Zone WAF Read**; a part it cannot read shows as a finding.
- **Admin › Settings › Edge monitoring › DNS only on purpose**: hostnames that are not proxied on purpose (such as
  a mail server) raise no finding; `*.example.com` covers its subdomains.

### Changed

- Cloud assets: a re-import or sync that only moves the *last seen* time counts as unchanged and no longer writes a
  History entry.
- Cloudflare zones synced before this release are relabelled *Cloudflare zone* on their next sync.

## [0.20.0-alpha] - 2026-11-11

### Added

- `make edge-rescore` (`php yii edge/rescore`): scores every edge finding again from its stored evidence, with the
  current settings and blocklist. Run it once after upgrading to clear the false *Got past the block* signals below.

### Fixed

- Edge findings: blocked addresses were flagged *Got past the block* although Cloudflare stopped every request. Two
  causes: the check counted the finding's whole history, including requests from before the block was added, and it
  compared request counts with security-event counts, which Cloudflare samples separately and which never quite
  agree. Blocked and challenged requests are now counted from the request rows' own security action (where the plan
  has `securityAction`; otherwise a small difference is treated as sampling noise), and only requests from a pull
  whose whole window came after the block was in the Cloudflare rule count as getting through. *Got through* on the
  findings list and page uses the same count.

## [0.19.0-alpha] - 2026-11-11

### Added

- **Actions** (*Operations › Actions*): remediation actions (`ACT-0001`…) with an owner, a due date, a priority and a
  status. Raise one from any risk, control, decision, incident, device, cloud asset or account, supplier or edge
  finding with *Raise an action* on the record's new **Actions** tab, or on its own for an audit or pen test finding.
  Closing an action needs its outcome (what was done and where the evidence is), and records who closed it and when.
  Actions have Notes, Files and History, appear in search, and overdue ones appear in the dashboard's *Needs
  attention*. If the record an action came from is deleted, the action shows it as deleted (*Risk #12 (deleted)*) and
  can still be edited and closed. Migration `m261109_200001`.
- **My work** (*Operations › My Work*): what you have to do, in one place: your overdue and upcoming actions, open
  incidents assigned to you, and the overdue reviews, treatments and control tests of the risks, controls and
  suppliers you own.
- **Two-step sign-in** (*Account › Sign-in security*, in the account menu). Each user can add an **authenticator app**
  (6-digit codes; any TOTP app) and **passkeys** (on a computer, a phone or a security key), and gets ten one-time
  **recovery codes**. After the password, Greywarden asks for a code, a recovery code or a passkey. Wrong codes count
  towards the sign-in lockout. Changing these methods asks for the password again unless you signed in in the last
  15 minutes, and every change is in the audit log.
- **Sign in with a passkey**: a passkey also signs in on its own, without a username or password (the device checks a
  fingerprint, face or PIN). Passkeys need Greywarden to be opened by name (`http://localhost:8080`, or a name over
  HTTPS), not on an IP address such as `127.0.0.1`. `WEBAUTHN_RP_ID` sets the name passkeys belong to.
- *Admin › Settings › Sign-in security* makes two-step sign-in optional, required for administrators or required for
  everyone. Users who must use it are sent to set it up first. *Admin › Users* shows who has it on, and an admin can
  reset a user's methods if they lose them (`make yii ARGS="user/reset-mfa <username>"` for the only admin).
- `TRUSTED_PROXIES`: the reverse proxy whose `X-Forwarded-*` headers Greywarden believes, so that behind an HTTPS
  proxy lockouts and the audit log see the real client address.
- Authenticator app secrets are encrypted with a key in `storage/keys/mfa.key`, which `scripts/backup.sh` now backs up
  with the uploaded files. Migration `m261109_100001`.

### Security

- The Content-Security-Policy no longer allows any inline script. Each page gets a new random nonce, and only the
  scripts Greywarden renders carry it, so a script injected into a page does not run. PHP now sends the policy; nginx
  sends a stricter one (no inline scripts) for the files it serves itself.
- The PHP image is built on Debian 13 (trixie) instead of 12 (bookworm): PHP 8.3.36, curl 8.14 and OpenSSL 3.5.
  nginx is 1.30 (was 1.27, no longer supported). Rebuild with `scripts/up.sh --build`; `scripts/deploy.sh` rebuilds
  production on its own.
- Updated chart.js to 4.6.1, Bootstrap Icons to 1.13.2 and yii2-bootstrap5 to 2.0.52.

### Fixed

- A reference number (RSK-0012, INC-0007...) is never handed out twice. Before, hard-deleting the newest record freed its
  number for the next one, and two records saved at the same moment could get the same number. Each prefix now has its
  own counter (migration `m261109_000001`).
- Threat Watch: an article whose CVEs matched two recent stories equally well joined either of them at random. It now
  joins the earlier story.

### Changed

- **CISA Advisories** is switched on for new installations. cisa.gov refused the old image's connections and accepts the
  new one. On an existing installation, switch it on in *Threat Intel › News Sources*.
- The README describes Greywarden as security management with threat intelligence, and says it is not a SIEM.

## [0.18.1-alpha] - 2026-11-09

### Fixed

- *Admin › Settings › Backups* rejected every ordinary path as containing control characters: the check in the browser
  matched digits and letters. The check on the server was always right.

## [0.18.0-alpha] - 2026-11-09

### Added

- **Backup directory** (*Admin › Settings › Backups*): choose where `scripts/backup.sh`, `make backup` and `scripts/deploy.sh`
  write backups: an absolute path (spaces are fine), `~/…` or a path relative to the checkout. Empty keeps the default,
  `backups/`, and `BACKUP_DIR` still overrides it. The script now prints the full path of each backup and the restore command.

## [0.17.0-alpha] - 2026-11-05

### Added

- **Threat Watch** (*Threat Intel › Threat Watch*): security news, government alerts, vendor advisories and threat research
  from 28 public feeds in one triage queue, so you no longer have to check each site. Articles about the same event are
  grouped into one story, and CVEs show whether they are in CISA KEV, used by ransomware, their EPSS chance of exploitation and
  their CVSS score. Stories rank from critical to low, with the reasons shown on each story. Mark stories relevant or dismiss
  them, singly or in bulk; a dismissed story comes back if it becomes critical or high. Critical and high stories also
  appear on the dashboard, and stories and CVEs are in the global search.
- **Watchlist** (*Threat Intel › Watchlist*): the products you care about, starting with common firewalls, VPNs, identity,
  email, EDR and cloud products, plus operating systems, infrastructure makers, cloud providers and suppliers from your
  registers. Each term shows how many stories it matches, and changes re-rank recent stories at once.
- **News Sources** (*Threat Intel › News Sources*): the health of each feed, *Read now*, and for admins switching sources off
  and adding any public RSS or Atom feed. The scheduler reads them every `THREAT_PULL_INTERVAL` minutes (default 15, `0` =
  off); `make threat-pull` and `make threat-status` do the same by hand. An optional free `NVD_API_KEY` makes CVSS scores arrive
  faster.
- **Threat Actors** (*Threat Intel › Threat Actors*): the groups MITRE ATT&CK tracks, with their aliases and the ones in your
  news first. Each actor's page lists the stories naming it, its techniques by tactic, and the mitigations MITRE recommends
  against it set against your controls and decisions, so you can see where you are exposed and which of its techniques
  you have already met in incidents and risks. Stories show the actors they name, and actors are in the global search.
  `make yii ARGS="threat/retag"` reads stored articles for group names again.
- **Raise a risk or incident from a story**: *Raise risk* and *Raise incident* open the form filled in from the story, with its
  coverage, CVEs, actors and matched products. Saving links the two and marks the story relevant.
- The bundled ATT&CK snapshot now includes threat groups, their aliases and the techniques they use.
- An `organisation` table. Threat Watch keeps shared public facts apart from each organisation's watchlist and triage, ready
  for Greywarden to serve several organisations later. Nothing changes while there is one.

## [0.16.0-alpha] - 2026-11-02

### Added

- Edge findings can be acted on in bulk. Tick findings in the grid (or the header box for the whole page) and a bar
  above it offers Block, Dismiss, Ignore and Reopen for all of them at once. When a whole page is ticked, *Select all
  matching findings* extends the selection to every finding matching the current filters, across all pages. A bulk
  block adds every address to the Cloudflare list in one update and reports any address that could not be blocked.

## [0.15.0-alpha] - 2026-10-30

### Added

- Risks have a new **Treated** status for when a treatment is finished. The risk stays open and keeps being reviewed,
  and someone accepts the residual risk left after treatment. A treated risk needs a mitigate, transfer or avoid
  treatment, a residual rating and an acceptance justification. Who accepted it and when are recorded the same way as
  for Accepted risks. Accepted is now for risks taken on without treatment. Treated risks are not counted as overdue
  for treatment.
- The management report's *Risk acceptances* section now lists treated risks as well as accepted ones, and shows each
  risk's status and treatment. The demo data includes a treated risk.

## [0.14.1-alpha] - 2026-10-30

### Fixed

- The supplier create and edit forms now have a Links section for linking related risks, incidents, decisions and the
  controls that rely on the supplier. Before this fix, those links could only be set from the other record's form. Cloud
  accounts are still linked from the cloud account's form.

## [0.14.0-alpha] - 2026-10-30

### Added

- Cloud configuration and findings. `scripts/aws-inventory.sh` now reads each resource's security settings (S3 Block
  Public Access, bucket policy and ACL exposure, encryption, versioning; IMDSv2 and the OS from Systems Manager on EC2;
  open security-group ports; load balancer listeners and TLS policies; public databases, backups and deletion
  protection; Lambda runtimes and function URL authentication; EKS endpoint access; IAM MFA, access key age and use,
  administrator access and role trust; KMS, secret and certificate rotation and expiry...) into a new Details column,
  plus one row with the account's own settings (root MFA and access keys, multi-Region CloudTrail, GuardDuty and EBS
  default encryption per Region, S3 Block Public Access, password policy). It needs `jq`.
- The import keeps the provider's resource type and the configuration, and works out findings graded critical, high,
  medium or low (`AwsConfig`). Asset pages say what the resource is (*S3 bucket*, *EBS volume*) and show a
  Configuration panel with its findings and settings; account pages show the account settings and their findings.
- The cloud asset list has a Findings column (sortable, filterable by severity), a *With findings* filter, category
  tabs with counts and the provider's type in the Type column; search matches provider types such as `s3:bucket`.
  The account list shows each account's findings.
- Demo data includes imported configuration for the AWS assets and accounts.

### Changed

- `scripts/aws-inventory.sh` leaves out AWS plumbing unless `--all` is given: unused default VPCs (with their
  security group, network ACL and internet gateway; listed on the account instead), default network ACLs, default
  security groups without rules, ElastiCache nodes of replication groups and IAM Identity Center roles.
- Importing a configuration sets *Encrypted at rest* and *Internet-facing* from it, so encryption cloud checks follow
  the real settings; assets imported without configuration keep the values entered by hand.
- The cloud asset list shows the environment under the account instead of in its own column.

## [0.13.0-alpha] - 2026-10-30

### Added

- `scripts/aws-inventory.sh` writes an AWS account's inventory as a CSV for `make import-cloud PROVIDER=aws`, using the
  local AWS CLI v2 and the default profile or any other in `~/.aws` (`--profile`, `--pick`, `--list-profiles`). It
  needs only read-only access (the `ReadOnlyAccess` policy), not Resource Explorer or AWS Config, and covers every
  resource type the import keeps (EC2, S3, load balancers, Lambda, RDS, IAM, KMS, CloudFront, Route 53, WAF and more)
  in every enabled Region, with Name tags and public IPs. Denied calls are listed and skipped.

## [0.12.0-alpha] - 2026-10-30

### Added

- Management reports (*Reporting › Management Reports*): a security posture report for last month, last quarter, the
  month or quarter so far, the year to date or custom dates, viewed in the browser or printed as a PDF. It opens with
  the overall status (Red / Amber / Green, suggested from the figures) and a management summary, up to eight headline figures
  compared with the start of the period, the previous period or the last report, and the points that need attention;
  then risk (start and end of the period by rating, heatmap, top risks, risks above appetite, changes, reviews),
  incidents (by severity, average time to detect / contain / close, lessons learned, controls that failed), controls
  and framework coverage, decisions and risk acceptances, devices, cloud and edge findings, suppliers, what falls due
  next, and an appendix with activity and how the figures are worked out.
- Report figures are frozen when generated. Risks, controls, decisions and suppliers at the start and end of the
  period are rebuilt from the audit trail, so later edits never change a report. Drafts can be regenerated; analysts
  approve a report (with an optional note), after which it is read-only, and administrators can withdraw the approval.
- *Admin › Settings › Management reports*: the risk appetite, the highest residual score accepted (default 9).
- Reports appear in search, and the demo data includes an approved report for last quarter and a draft for this month.

## [0.11.0-alpha] - 2026-10-29

### Added

- Supplier Register (*Operations › Supplier Register*): the third parties you rely on, with what they provide, the data
  and access they have, the security terms of the contract (data processing agreement, breach notification, right to
  audit, notice period), a security contact and an exit plan. Each supplier gets a **tier** (1 critical, 2 important,
  3 standard) worked out from its criticality, data, personal data and access, which sets how often it is reviewed
  (12 / 24 / 36 months). The supplier page has Assurance (certificates and reports with expiry dates), Reviews, Notes,
  Links, Files and History tabs, and a PDF.
- Supplier checks: a control can be checked on suppliers of chosen tiers, recorded per supplier (pass / fail), read
  from the DPA answer (personal data only) or from the supplier's assurance (passes while something is current).
  Suppliers show compliant / non-compliant / not assessed, and the *Supplier checks* filter lists these controls.
- Cloud accounts belong to a supplier (*Supplier* on the account form), and risks, incidents, decisions and controls
  link to suppliers. Suppliers appear in search, the incident / risk / decision / control PDFs, and on the dashboard:
  overdue supplier reviews in the *Overdue reviews* tile, and *Needs attention* groups for suppliers failing checks,
  overdue reviews, assurance expiring within 60 days and notice periods closing within 60 days.
- `make suppliers-from-cloud AS=<user> [DRY_RUN=1]`: adds one supplier per vendor of the cloud accounts in service
  (Google Cloud and Google Workspace become one *Google*), without linking the accounts.

## [0.10.1-alpha] - 2026-10-29

### Changed

- Incident Log: the grid now opens on **All** incidents (closed ones included) instead of only open ones. The
  **Open** filter is still one click away, and the dashboard's open-incident links keep using it.
- Risk Register: the grid now opens on **All** risks (closed ones included) instead of only open ones. The **Open**
  filter is still one click away, and the dashboard's open-risk links and heatmap cells keep using it.

## [0.10.0-alpha] - 2026-10-29

### Added

- Evidence files on controls: the control's create / edit form can attach files under its Evidence field. They are
  checked like any other upload (a refused file keeps the whole form from saving), listed under Evidence on the
  Details tab and in the control PDF, and also appear on the Files tab marked *Evidence of the control*.

### Fixed

- Demo reset (`php yii seed/demo --reset=1`): it now also removes the notes and attached files of the wiped records,
  including the stored files. Before, they were left behind and, once ids restarted at 1, showed up on the new demo
  records.

## [0.9.0-alpha] - 2026-10-29

### Added

- Files on incident timeline entries: an entry can link a file already on the incident or attach a new one in the
  same step (it also appears on the incident's **Files** tab). The entry keeps the file's name if the file is later
  removed, and the incident PDF names the file under the entry. A refused entry keeps its text for another try.
- Notes on risks, decisions, cloud accounts and cloud assets: the same **Notes** tab as controls (dated, signed,
  never edited, optionally linking a file), with *Note added* / *Note removed* in each record's History and a
  **Notes** section in the risk and decision PDFs. Incidents keep using their Timeline.
- Completed reviews on risks and decisions: a **Reviews** tab with **Record a review** (reviewed on, reviewed by,
  outcome, next review date). Recording one moves the record's review date on, so it no longer shows as overdue, and
  writes a single *Review recorded* entry in History. The review history shows the date each review was due and
  flags late ones, and the details panel shows **Last reviewed** with the date and reviewer. The risk and decision
  PDFs have a **Review history** section. A closed risk, or a decision no longer in force, can be given a final review
  with no next date. The reviewer, whoever recorded the review, or an administrator can remove a review: the review
  date stays as it is and History keeps the text. Migration `m261029_300001`. The demo data includes a few reviews.

### Changed

- Controls, decisions, incidents, cloud accounts and cloud assets now list the latest record first (reference
  descending) by default, as the Risk Register already did. Decisions were sorted by decision date and incidents by
  detection time. Column sorting is unchanged.

## [0.8.1-alpha] - 2026-10-29

### Fixed

- Scheduler container: it inherited the php-fpm image's `SIGQUIT` stop signal, so CLI `php yii schedule/run` dumped
  core (systemd-coredump reports) every time the stack was stopped, recreated or deployed. It now stops with
  `SIGTERM`. The test runner checks this for the development and production compose files.

## [0.8.0-alpha] - 2026-10-29

### Added

- Risk form: a collapsible **How to score likelihood and impact** guide above the inherent score. It explains each
  of the five likelihood levels (over the next 12 months) and impact levels (the realistic worst case), how
  inherent, residual and target scores differ, and the rating bands. Controls that only monitor or report, such as
  DMARC `p=none`, do not lower residual likelihood.

## [0.7.0-alpha] - 2026-10-29

### Added

- Notes on controls: a **Notes** tab logs short dated notes ("Emailed DevOps requesting xyz, copy saved in Files"),
  stamped with the time and author and never edited. A note can link a file already on the control or attach a new
  one in the same step, and keeps the file's name if the file is later removed. Notes appear in the control's
  History (*Note added* / *Note removed*) and in a **Notes** section of the control PDF. Authors and administrators
  can remove a note; archived controls are read-only.

### Fixed

- Dashboard **Overdue reviews** tile: it counts risks and decisions but always opened the risk list, which was empty
  when only decisions were overdue. It now opens the list that has overdue reviews. When both lists do, the
  **Risks** and **Decisions** rows each link to their own list.

## [0.6.2-alpha] - 2026-10-29

### Fixed

- Edge pulls: the security-events query sent the `requestSource` filter, which only request analytics accept, so
  Cloudflare rejected it ("unknown arg requestSource") and addresses it had already blocked or challenged could
  still open findings.
- A fresh development stack (and CI) could break its `vendor/` folder: the php and scheduler containers both ran
  `composer install` into the shared code at the same time. The install now takes a lock, and `scripts/up.sh` /
  `make wait` wait until it is released.

## [0.6.1-alpha] - 2026-10-29

### Added

- A `scheduler` container (same image as php, `php yii schedule/run`) runs Greywarden's scheduled jobs, so no host
  crontab is needed: Cloudflare edge pulls every `EDGE_PULL_INTERVAL` minutes (default 15, `0` = off), and expired
  blocks out of Cloudflare hourly when edge pulls are off. Jobs that need Cloudflare wait until it is configured.
  `make logs s=scheduler` shows what it did; `php yii schedule/status` lists the jobs.

## [0.6.0-alpha] - 2026-10-29

### Added

- Edge findings (Threat Intel › Edge Findings): pulls the zone's Cloudflare traffic analytics (`make edge-pull`, every
  15 minutes from cron, or *Pull now*) and opens one finding per address that probes for secrets and admin pages,
  enumerates paths, sends attack payloads, uses scanner tools or floods the site, scored with explained signals and
  checked against the intel sources. A sensitive path that answered 200 is flagged as a possible exposure. Each
  finding recommends actions: raise an incident (prefilled), block for a set number of days through the Cloudflare
  rule, dismiss or ignore. The page also suggests one WAF rule that blocks the probe paths for everyone and lists
  networks with repeat findings. Migration `m261029_000001`; the Cloudflare token also needs Zone › Analytics › Read.
- Admin › Settings › Edge monitoring: paths your sites serve, addresses never to flag, the score that opens a
  finding, the default block length and the flood threshold.
- `make edge-status` shows the zone's analytics limits and recent pulls; high-priority edge findings appear under
  Needs attention on the dashboard and in global search.

### Changed

- *Add to Cloudflare* now puts addresses and networks into a Cloudflare IP list (`greywarden_blocklist`, created on
  first use) instead of writing each one into the rule, so the rule stays short however many are blocked. A single
  WAF custom rule named **Greywarden Blocklist** blocks the list and every blocked ASN; Greywarden owns its expression
  and keeps its action on Block. When the rule is missing, Greywarden creates it disabled and tells you to move it to
  the right place in Cloudflare and enable it. The token also needs Account › Account Filter Lists › Edit and
  Zone › Zone › Read (or set `CLOUDFLARE_ACCOUNT_ID`); `CLOUDFLARE_RULE_NAME` is no longer used.
- Expired blocklist entries are now taken out of Cloudflare (`make expire-blocks`, also run by every edge pull)
  instead of staying in it until unblocked.

### Upgrading

- Run `make cloudflare-migrate DRY_RUN=1`, then `make cloudflare-migrate` once: it moves the entries already in
  Cloudflare into the list and the new rule, and takes Greywarden's conditions out of the old "Block Bad Actors"
  rule (`OLD_RULE=` for another name), keeping anything you wrote by hand.

## [0.5.0-alpha] - 2026-10-28

### Added

- Incident PDF report for management and non-technical staff: a PDF button on every incident produces an interim report
  while it is open and the final report once closed, with a plain-English summary, what the status and severity mean,
  what was affected, the regulator position, key dates and response times, actions, root cause and lessons, controls,
  the full timeline and a technical appendix. Exports are recorded in the incident's History.
- *Management summary* field on incidents (migration `m261028_200001`): a plain-English summary that opens the report;
  the description is used when it is blank. Incident search also matches it.
- Admin › Settings › Incident reports: reword what each incident status and severity means in the report.

## [0.4.2-alpha] - 2026-10-28

### Changed

- Cloud import: subnets and individual disk / database snapshots (AWS EC2 and RDS snapshots, Azure and Google Cloud
  disk snapshots) are no longer imported. Automated snapshots appear and expire daily and a cloud has dozens of
  subnets, so they buried the register. Backup vaults are still imported (Google Cloud Backup and DR vaults are new),
  and assets already imported are kept.

### Fixed

- AWS import from the Resource Explorer console CSV: resources without a Name tag were named "(not tagged)"; they are
  now named after their ARN.

## [0.4.1-alpha] - 2026-10-28

### Changed

- `make import-devices`, `make import-cloud` and `make sync-cloudflare`: `AS=` (`--user`) accepts the user's email as
  well as the username, like the sign-in form.

## [0.4.0-alpha] - 2026-10-28

### Added

- **Cloud Inventory**: a register of cloud accounts (AWS accounts, Azure subscriptions, Google Cloud projects and SaaS
  tenants such as Google Workspace, Microsoft 365, GitHub and Cloudflare; references `ACC-0001`...) and the cloud
  assets in them (`CLD-0001`...): instances, container clusters, serverless functions, VPCs, subnets, security groups,
  load balancers, gateways, buckets, volumes, backups, databases, queues, IAM roles and users, keys, secrets,
  certificates, DNS zones, domains, CDNs, WAF policies, repositories and SaaS integrations. Each asset records its
  region, resource ID (ARN), environment, owner, criticality, data classification, whether it is internet-facing,
  its public IPs and endpoints, encryption at rest and, for instances, the OS (unsupported images are flagged like
  devices). Filters for non-compliant, not assessed, internet-facing, not seen recently, OS end of support and
  archived; an account that still has assets cannot be deleted. Accounts and assets take Files (evidence) and have
  a full history.
- **Cloud checks** in the Control Register: a control can be checked on cloud assets of chosen resource types and / or
  on cloud accounts, recorded per record (pass / fail), from an instance's OS (*Supported OS*) or from the asset's
  *Encrypted at rest* answer. Assets and accounts get a posture (compliant / non-compliant / not assessed), the
  control page shows the results with links to the matching assets, and the Cyber Essentials page lists the cloud
  checks mapped to its requirements. Compliance stays rolled up through controls, as for devices.
- Risks and incidents can name **affected cloud assets** and decisions **related cloud assets** (also in the risk
  and decision PDFs); the asset page lists them, with the ATT&CK techniques observed on its incidents and its
  Enterprise ATT&CK platforms (IaaS, SaaS, Office Suite, Identity Provider, Containers, plus the guest OS).
- The dashboard has *Cloud assets* and *Cloud compliance* tiles (two rows of five on wide screens), a *Cloud posture*
  chart, and *Needs attention* groups for internet-facing cloud assets failing checks, non-compliant cloud assets and
  accounts, cloud instances on an unsupported OS and cloud assets not seen recently. Global search finds accounts
  and assets (reference, name, resource ID, account identifier, public IP or endpoint), and an IP investigation
  recognises your own cloud assets' public addresses.
- The demo data includes five cloud accounts, fifteen assets and three new cloud-check controls; the existing
  *Cloud storage guardrails* and *Supported operating systems* controls are also checked on buckets and instances.
- **Cloud imports**: `make import-cloud FILE=… PROVIDER=aws|azure|gcp AS=<user> [ACCOUNT=ACC-…] [DRY_RUN=1]` reads an
  AWS Resource Explorer or AWS Config export, an Azure Resource Graph export or a Google Cloud Asset Inventory export
  (the CLI's JSON or the console's CSV) and creates or refreshes the matching cloud assets. Only security-relevant
  resource types are imported (the rest are skipped and counted); missing accounts are created for review; assets are
  matched on the provider's resource ID, so later exports update them and *Not seen recently* starts working; fields
  edited in Greywarden are never overwritten. Greywarden stores no cloud credentials: the README lists the commands
  that produce each export.
- `make sync-cloudflare` adds and refreshes your Cloudflare zones as DNS zone assets, using the existing
  `CLOUDFLARE_API_TOKEN` (needs Zone › Zone › Read).

## [0.3.0-alpha] - 2026-10-28

### Added

- Unsupported operating system detection: devices are matched against a built-in catalogue of vendor end-of-support
  dates (Windows, Windows Server, macOS, iOS/iPadOS, Android, Ubuntu, Debian, RHEL and rebuilds, CentOS, Amazon
  Linux). The inventory and device page flag *Unsupported OS* (red) or *OS support ending* (amber, within
  `device.osWarningDays`, default 90), the device page shows the end-of-support date (Apple and Android dates are
  marked as estimated), and there is an *OS end of support* filter, an *Unsupported OS* count on the Active devices
  KPI and a *Needs attention* group. Add or correct dates in `device.osEndOfSupport`.
- *Supported OS* device-check method in the Control Register: the check fails once a device's OS is past its end of
  support, so the device is non-compliant, and is not assessed when the OS or version has no known date. A migration
  adds a *Supported operating systems* control (laptops, desktops, servers, VMs, phones and tablets; implemented,
  mapped to A.8.8, CE-SU-1, CE-SU-2, CC7.1, PR.PS-02, B4.d and ATT&CK M1051), so existing devices on an unsupported OS
  become non-compliant after upgrading.
- Last seen is graded: amber after `device.staleDays` (30) and red, flagged *missing*, after
  `device.staleCriticalDays` (90). The last-patched date is red when the device fails a patch-age check.

### Fixed

- `make import-devices` without `AS=` no longer fails with *User 'as' not found*: make's built-in `AS` (the
  assembler, `as`) was being passed as `--user`. The import now runs with no recorded user, as documented.

## [0.2.0-alpha] - 2026-10-28

### Added

- `SPAMHAUS_DQS_KEY`: with a free Spamhaus Data Query Service key, the DNS blocklist check queries ZEN via
  `zen.dq.spamhaus.net`, which works through public resolvers.
- SOC 2 compliance module: the 61 AICPA 2017 Trust Services Criteria (paraphrased), mappable from controls, with a
  readiness view under *Compliance → SOC 2*. Security is always in scope; Availability, Confidentiality, Processing
  integrity and Privacy are added in Admin › Settings.
- NIST CSF 2.0 compliance module: the 106 CSF 2.0 subcategories in NIST's wording, mappable from controls, with a
  current-profile view under *Compliance → NIST CSF 2.0*.
- NCSC Cyber Assessment Framework 4.0 compliance module: the 41 contributing outcomes (Open Government Licence v3.0),
  mappable from controls, with an assessment view under *Compliance → NCSC CAF*.
- *Admin › Settings › Compliance frameworks*: switch ISO 27001, Cyber Essentials, SOC 2, NIST CSF 2.0 and the NCSC CAF
  on or off. A framework that is off is hidden everywhere, but its applicability decisions and control mappings are
  kept. All are on by default.
- Incidents record which security properties were affected (confidentiality, integrity, availability). Any
  combination can be ticked; the incident log shows them as C / I / A and can be filtered by each.

### Fixed

- Without a DQS key, Spamhaus ZEN refusing a public resolver now shows as *unavailable* with a hint, not as an
  error. Unknown Spamhaus error codes (127.255.255.x) are reported as errors instead of being counted as listings.

### Removed

- The committed `.vscode/` editor settings. Editor settings are now ignored and the leak check refuses `.vscode/`,
  `.idea/` and `*.code-workspace`.

## [0.1.0-alpha] - 2026-10-27

First public release.

### Added

- Risk Register: 5×5 inherent and residual scoring, treatment, acceptance, target risk, heatmap, review and
  treatment deadlines, and a flag for risks that rely on a weak control.
- Control Register: owners, types, status, effectiveness tests and a test schedule; links to risks, decisions,
  incidents and ATT&CK mitigations; ISO 27001:2022 Statement of Applicability and Cyber Essentials readiness;
  device checks applied to the inventory.
- Decision Log with options, rationale and supersession; Incident Log with the NIST lifecycle, a timeline, the
  72-hour regulator deadline and response metrics.
- Device Inventory with lifecycle, network data, device-check posture and Google Workspace import.
- Dashboard with KPI tiles, heatmap, incident trend, device posture, control effectiveness and a "needs attention"
  list.
- MITRE ATT&CK Enterprise bundled for offline use: matrix, technique links, mitigation coverage and gap analysis.
- Threat intel: an explainable IP / ASN assessment from free sources and cached feeds, analyst verdicts, and a
  blocklist with firewall rules and an optional Cloudflare WAF update.
- Evidence attachments, PDF export of risks, controls and decisions, roles (admin / analyst / viewer), a per-field
  audit trail, archive and restore, and global search.
- Branding in Admin › Settings: display name, organisation, logo, sign-in text and the PDF marking.
- A production stack built from signed release tags (`scripts/deploy.sh`), separate from the development stack.
- Licensed under the Apache License 2.0.
- Repository safeguards: git hooks with a leak check and signed-push rules, and CI with all test suites, a secret
  scan and a production image build.

[Unreleased]: https://github.com/jhmonteseguro/greywarden/compare/v0.22.1-beta...HEAD
[0.22.1-beta]: https://github.com/jhmonteseguro/greywarden/compare/v0.22.0-beta...v0.22.1-beta
[0.22.0-beta]: https://github.com/jhmonteseguro/greywarden/compare/v0.21.0-alpha...v0.22.0-beta
[0.21.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.20.0-alpha...v0.21.0-alpha
[0.20.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.19.0-alpha...v0.20.0-alpha
[0.19.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.18.1-alpha...v0.19.0-alpha
[0.18.1-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.18.0-alpha...v0.18.1-alpha
[0.18.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.17.0-alpha...v0.18.0-alpha
[0.17.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.16.0-alpha...v0.17.0-alpha
[0.16.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.15.0-alpha...v0.16.0-alpha
[0.15.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.14.1-alpha...v0.15.0-alpha
[0.14.1-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.14.0-alpha...v0.14.1-alpha
[0.14.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.13.0-alpha...v0.14.0-alpha
[0.13.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.12.0-alpha...v0.13.0-alpha
[0.12.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.11.0-alpha...v0.12.0-alpha
[0.11.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.10.1-alpha...v0.11.0-alpha
[0.10.1-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.10.0-alpha...v0.10.1-alpha
[0.10.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.9.0-alpha...v0.10.0-alpha
[0.9.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.8.1-alpha...v0.9.0-alpha
[0.8.1-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.8.0-alpha...v0.8.1-alpha
[0.8.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.7.0-alpha...v0.8.0-alpha
[0.7.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.6.2-alpha...v0.7.0-alpha
[0.6.2-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.6.1-alpha...v0.6.2-alpha
[0.6.1-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.6.0-alpha...v0.6.1-alpha
[0.6.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.5.0-alpha...v0.6.0-alpha
[0.5.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.4.2-alpha...v0.5.0-alpha
[0.4.2-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.4.1-alpha...v0.4.2-alpha
[0.4.1-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.4.0-alpha...v0.4.1-alpha
[0.4.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.3.0-alpha...v0.4.0-alpha
[0.3.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.2.0-alpha...v0.3.0-alpha
[0.2.0-alpha]: https://github.com/jhmonteseguro/greywarden/compare/v0.1.0-alpha...v0.2.0-alpha
[0.1.0-alpha]: https://github.com/jhmonteseguro/greywarden/releases/tag/v0.1.0-alpha
