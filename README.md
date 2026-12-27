<p align="center">
  <img src="icons/harbour-tech-calendar-512.png" alt="Tech-Calendar Icon" width="128" />
</p>

<h1 align="center">Tech-Calendar (Alpha)</h1>

<p align="center">
  Early test builds for <strong>Tech-Calendar</strong> — a clean, native Sailfish OS calendar app.
</p>

---

This repository is the **Alpha testing channel** for **Tech-Calendar** (`harbour-tech-calendar`). New features, UI changes, and fixes land here first so they can be tested on real Sailfish OS devices before being promoted to the stable repository.

- **Looking for verified, stable releases?** Head over to [ihusky02/Tech-Calendar](https://github.com/ihusky02/Tech-Calendar).
- **Expect rough edges here:** Alpha builds may change quickly or contain bugs while new views and sync improvements are being tested.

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

## Complete Uninstall (`uninstall.sh`)

Every installation ships with a dedicated clean uninstaller ([`uninstall.sh`](uninstall.sh)) installed to `/usr/share/harbour-tech-calendar/uninstall.sh`. By default it removes **everything** belonging to Tech-Calendar — system files, desktop entry, icons, D-Bus service, the TechApps Settings plugin (plus the shared TechApps hub if no other TechApps remain), and all per-user config, cache, and Sailjail directories (`~/.local/share/harbour-tech-calendar`, `~/.local/share/org.techcalendar`, `~/.config/*`, `~/.cache/*`). Native Sailfish OS `mKCal` calendars are never deleted.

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
