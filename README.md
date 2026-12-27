<p align="center">
  <img src="icons/harbour-tech-calendar-512.png" alt="Tech-Calendar Icon" width="128" />
</p>

<h1 align="center">Tech-Calendar (Alpha)</h1>

<p align="center">
  Early test builds for <strong>Tech-Calendar</strong> — a clean, native Sailfish OS calendar app built with Silica and mKCal.
</p>

---

This repository is the **Alpha testing channel** for **Tech-Calendar** (`harbour-tech-calendar`). New features, UI changes, and fixes land here first so they can be tested on real Sailfish OS devices before being promoted to the stable repository.

- **Looking for verified, stable releases?** Head over to [ihusky02/Tech-Calendar](https://github.com/ihusky02/Tech-Calendar).
- **Expect rough edges here:** Alpha builds may change quickly while new features are being tested.

## What's New in `v0.1.3-alpha.1`

- **Fixed Event Saving under Sailjail (`Privileged` + Writable Calendar Auto-Resolution):**
  - Added the missing `Privileged` Sailjail permission in `harbour-tech-calendar.desktop` so `mKCal` can reliably lock, read, and write to Sailfish OS's privileged calendar database.
  - Updated `EventEditorPage.qml` to automatically select a valid writable calendar (default notebook or first writable calendar) instead of relying on lazy `ContextMenu` initialization, and normalized all-day start/end timestamps.
- **Full Recurring Events & Custom Repeat Periods:**
  - Added native `mKCal` recurrence support directly in the event editor: **Every day**, **Every week**, **Every 2 weeks**, **Selected weekdays** (interactive Mon–Sun toggle strip), **Every month**, and **Every year**.
  - Added flexible repeat duration options: **Indefinitely**, **For a custom period** (any number of days, weeks, months, or years with live end-date preview), or **Until a specific date** (`DatePickerDialog`).
  - Added recurrence summaries in Event Details plus separate **Delete this occurrence** and **Delete entire series** actions.
- **Fixed Cloud Calendar Synchronization (Buteo / Google Calendar / CalDAV):**
  - Replaced external `dbus-send` subprocess calls (which are blocked inside Sailjail's `--private-bin=sailfish-qml` sandbox) with native `python3-dbus` calls directly over Session D-Bus.
  - Updated Buteo profile discovery to query `com.meego.msyncd.syncProfilesByType("sync")` and inspect profile XMLs, properly finding hidden enabled Sailfish OS account profiles such as `google.Calendars-*` and CalDAV accounts while skipping disabled templates.
- **Unified TechApps Settings Hub & Complete Clean Uninstaller (`uninstall.sh`):**
  - Bundles the shared **Settings → System → TechApps** hub plugin and [`uninstall.sh`](uninstall.sh) (also installed to `/usr/share/harbour-tech-calendar/uninstall.sh`).

### About Tech-Calendar
A native Sailfish OS Silica calendar built on `org.nemomobile.calendar` (`mKCal`), offering Agenda, Month, 3-Day, Week, and Day views alongside two-way sync with existing Sailfish OS Google Calendar and CalDAV accounts plus native reminders.

## Complete Uninstall (`uninstall.sh`)

Every installation ships with a dedicated clean uninstaller ([`uninstall.sh`](uninstall.sh)) installed to `/usr/share/harbour-tech-calendar/uninstall.sh`. By default it removes **everything** belonging to Tech-Calendar — system files, desktop entry, icons, D-Bus service, the TechApps Settings plugin (plus the shared TechApps hub if no other TechApps remain), and all per-user config, cache, and Sailjail directories. Native Sailfish OS `mKCal` calendars are never deleted.

```bash
# Complete clean uninstall directly on Sailfish OS (removes app + all user settings/cache):
devel-su sh /usr/share/harbour-tech-calendar/uninstall.sh

# Or from the cloned repository (local or remote over SSH):
devel-su sh uninstall.sh
sh uninstall.sh defaultuser@192.168.2.15

# Remove only system files while preserving user preferences:
devel-su sh /usr/share/harbour-tech-calendar/uninstall.sh --keep-data
```

## Built with AI & Vibe Coding

Tech-Calendar is built collaboratively through human-guided vibe coding with **Antigravity (Google DeepMind)**.

## License

Licensed under **GPL-3.0-or-later** — see [`LICENSE`](LICENSE).
