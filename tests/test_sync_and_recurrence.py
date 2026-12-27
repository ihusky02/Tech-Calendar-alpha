#!/usr/bin/env python3
"""Unit tests for Tech-Calendar Sailjail permissions, Buteo sync discovery, and recurrence UI."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "python"))

import techcalendar_backend as backend  # noqa: E402


GOOGLE_ENABLED_HIDDEN_XML = """<?xml version="1.0" encoding="UTF-8"?>
<profile type="sync" name="google.Calendars-1">
    <key name="accountid" value="1"/>
    <key name="category" value="google.Calendars"/>
    <key name="enabled" value="true"/>
    <key name="hidden" value="true"/>
    <key name="use_accounts" value="true"/>
</profile>
"""

GOOGLE_TEMPLATE_DISABLED_XML = """<?xml version="1.0" encoding="UTF-8"?>
<profile type="sync" name="google.Calendars">
    <key name="category" value="google.Calendars"/>
    <key name="enabled" value="false"/>
    <key name="hidden" value="true"/>
    <key name="use_accounts" value="false"/>
</profile>
"""

CALDAV_ENABLED_XML = """<?xml version="1.0" encoding="UTF-8"?>
<profile type="sync" name="caldav-sync-2">
    <key value="true" name="enabled"/>
    <key value="2" name="accountid"/>
</profile>
"""

CONTACTS_XML = """<?xml version="1.0" encoding="UTF-8"?>
<profile type="sync" name="google.Contacts-1">
    <key name="enabled" value="true"/>
</profile>
"""


class FakeMsyncdIface:
    def __init__(self) -> None:
        self.started = []

    def syncProfilesByType(self, ptype: str):
        assert ptype == "sync"
        return [
            "google.Calendars-1",
            "google.Calendars",
            "google.Contacts-1",
            "caldav-sync-2",
        ]

    def syncProfile(self, name: str) -> str:
        mapping = {
            "google.Calendars-1": GOOGLE_ENABLED_HIDDEN_XML,
            "google.Calendars": GOOGLE_TEMPLATE_DISABLED_XML,
            "google.Contacts-1": CONTACTS_XML,
            "caldav-sync-2": CALDAV_ENABLED_XML,
        }
        return mapping[name]

    def startSync(self, name: str) -> bool:
        self.started.append(name)
        return True


class TestTechCalendarSyncAndRecurrence(unittest.TestCase):
    def test_desktop_has_privileged_permission_for_mkcal(self) -> None:
        desktop = (ROOT / "harbour-tech-calendar.desktop").read_text(encoding="utf-8")
        self.assertIn("Calendar;", desktop)
        self.assertIn("Synchronization;", desktop)
        self.assertIn("Privileged;", desktop)

    def test_profile_xml_classifier(self) -> None:
        self.assertTrue(backend._is_enabled_calendar_profile_xml("google.Calendars-1", GOOGLE_ENABLED_HIDDEN_XML))
        self.assertTrue(backend._is_enabled_calendar_profile_xml("caldav-sync-2", CALDAV_ENABLED_XML))
        self.assertFalse(backend._is_enabled_calendar_profile_xml("google.Calendars", GOOGLE_TEMPLATE_DISABLED_XML))
        self.assertFalse(backend._is_enabled_calendar_profile_xml("google.Contacts-1", CONTACTS_XML))

    def test_dbus_profile_discovery_finds_hidden_google_and_caldav(self) -> None:
        fake = FakeMsyncdIface()
        profs = backend._list_buteo_calendar_profiles_dbus(fake)
        self.assertEqual(profs, ["google.Calendars-1", "caldav-sync-2"])

    def test_trigger_buteo_sync_uses_python_dbus_without_dbus_send(self) -> None:
        fake_iface = FakeMsyncdIface()
        emitted = []

        class FakeDbusModule:
            @staticmethod
            def SessionBus():
                return mock.MagicMock()

            @staticmethod
            def Interface(_obj, _name):
                return fake_iface

        with mock.patch.object(backend, "dbus", FakeDbusModule), \
             mock.patch.object(backend.shutil, "which", return_value=None), \
             mock.patch.object(backend, "_emit", side_effect=lambda ev, p: emitted.append((ev, p))):
            res = backend.trigger_buteo_sync()
            self.assertTrue(res["ok"])
            # Wait briefly for worker thread
            import time
            for _ in range(40):
                if emitted:
                    break
                time.sleep(0.05)

        self.assertEqual(fake_iface.started, ["google.Calendars-1", "caldav-sync-2"])
        self.assertEqual(len(emitted), 1)
        ev_name, payload = emitted[0]
        self.assertEqual(ev_name, "syncFinished")
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["count"], 2)

    def test_editor_has_recurrence_and_writable_calendar_resolution(self) -> None:
        qml = (ROOT / "qml" / "pages" / "EventEditorPage.qml").read_text(encoding="utf-8")
        for token in (
            "CalendarEvent.RecurDaily",
            "CalendarEvent.RecurWeekly",
            "CalendarEvent.RecurBiweekly",
            "CalendarEvent.RecurWeeklyByDays",
            "CalendarEvent.RecurMonthly",
            "CalendarEvent.RecurYearly",
            "setRecurEndDate",
            "unsetRecurEndDate",
            "computeDurationEndDate",
            "resolveWritableCalendar",
            "mod.save()",
        ):
            self.assertIn(token, qml)

    def test_detail_page_displays_recurrence_summary_and_series_delete(self) -> None:
        qml = (ROOT / "qml" / "pages" / "EventDetailPage.qml").read_text(encoding="utf-8")
        self.assertIn("formatRecurrenceSummary", qml)
        self.assertIn("delete_series", qml)
        self.assertIn("delete_occurrence", qml)


if __name__ == "__main__":
    unittest.main()
