#!/usr/bin/env python3
"""techcalendar_backend.py - Lightweight Python 3 backend for Tech-Calendar (Sailfish OS).

Handles non-realtime tasks alongside native org.nemomobile.calendar (mKCal):
1. Persistent user preferences (default view mode, week start, time format)
2. System language & version detection (supporting runtime overrides)
3. Triggering native Sailfish OS Buteo calendar synchronization (Google / CalDAV)
   via D-Bus (com.meego.msyncd)
4. SHA-256-verified auto-updates from GitHub Releases into
   ~/.local/share/harbour-tech-calendar/runtime/

Pure Python 3 standard library only (zero external dependencies).
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import tarfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

try:
    import pyotherside  # type: ignore
except ImportError:
    pyotherside = None

APP_NAME = "harbour-tech-calendar"
GITHUB_REPO_STABLE = "ihusky02/Tech-Calendar"
GITHUB_REPO_ALPHA = "ihusky02/Tech-Calendar-alpha"
GITHUB_REPO = GITHUB_REPO_STABLE
ALLOWED_DL_PREFIXES = (
    f"https://github.com/{GITHUB_REPO_STABLE}/",
    f"https://github.com/{GITHUB_REPO_ALPHA}/",
    "https://objects.githubusercontent.com/",
    "https://release-assets.githubusercontent.com/",
)

USER_DATA_DIR = Path.home() / ".local" / "share" / APP_NAME
RUNTIME_DIR = USER_DATA_DIR / "runtime"
SETTINGS_FILE = USER_DATA_DIR / "settings.json"
UPDATE_META_FILE = USER_DATA_DIR / "update_check.json"
UPDATE_CHANNEL_FILE = USER_DATA_DIR / "update_channel"
SYS_APP_DIR = Path("/usr/share") / APP_NAME

DEFAULT_SETTINGS: Dict[str, Any] = {
    "defaultView": "agenda",        # agenda | month | three_day | week | day
    "firstDayOfWeek": 1,            # 1 = Monday, 0 = Sunday
    "use24HourFormat": True,
    "showWeekNumbers": True,
    "defaultReminderMinutes": 15,   # -1 = none, 0 = at time, 15, 30, 60, 1440
}

_update_lock = threading.Lock()


def _emit(event_name: str, payload: Any) -> None:
    if pyotherside is not None:
        try:
            pyotherside.send(event_name, payload)
        except Exception:
            pass


def _ensure_data_dir() -> None:
    USER_DATA_DIR.mkdir(parents=True, exist_ok=True)


def get_current_version() -> str:
    candidates = [
        RUNTIME_DIR / "VERSION",
        Path(__file__).resolve().parent.parent / "VERSION",
        SYS_APP_DIR / "VERSION",
    ]
    for path in candidates:
        try:
            if path.is_file():
                ver = path.read_text(encoding="utf-8").strip()
                if ver:
                    return ver
        except Exception:
            continue
    return "0.1.0"


def get_system_language() -> str:
    for env_key in ("LC_ALL", "LC_MESSAGES", "LANGUAGE", "LANG"):
        val = os.environ.get(env_key, "").strip()
        if val and val.upper() not in ("C", "POSIX"):
            code = val.split(":")[0].split(".")[0].split("_")[0].lower()
            if len(code) == 2 and code.isalpha():
                return code

    locale_conf = Path.home() / ".config" / "user-dirs.locale"
    try:
        if locale_conf.is_file():
            val = locale_conf.read_text(encoding="utf-8").strip()
            code = val.split("_")[0].lower()
            if len(code) == 2 and code.isalpha():
                return code
    except Exception:
        pass
    return "en"


def load_settings() -> Dict[str, Any]:
    merged = dict(DEFAULT_SETTINGS)
    try:
        if SETTINGS_FILE.is_file():
            raw = json.loads(SETTINGS_FILE.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                for key, default_val in DEFAULT_SETTINGS.items():
                    if key in raw:
                        merged[key] = raw[key]
    except Exception:
        pass
    return merged


def save_settings(updates: Dict[str, Any]) -> Dict[str, Any]:
    _ensure_data_dir()
    current = load_settings()
    if isinstance(updates, dict):
        for key in DEFAULT_SETTINGS:
            if key in updates:
                current[key] = updates[key]
    tmp_path = SETTINGS_FILE.with_suffix(".json.tmp")
    tmp_path.write_text(json.dumps(current, indent=2, sort_keys=True), encoding="utf-8")
    os.replace(tmp_path, SETTINGS_FILE)
    return {"ok": True, "settings": current}


def _list_buteo_calendar_profiles() -> List[str]:
    """Query msyncd over D-Bus for calendar-capable sync profiles (Google/CalDAV)."""
    profiles: List[str] = []
    if shutil.which("dbus-send") is None:
        return profiles
    try:
        proc = subprocess.run(
            [
                "dbus-send",
                "--session",
                "--print-reply",
                "--dest=com.meego.msyncd",
                "/synchronizer",
                "com.meego.msyncd.allVisibleSyncProfiles",
            ],
            capture_output=True,
            text=True,
            timeout=6,
        )
        if proc.returncode != 0:
            return profiles
        xml_blobs = re.findall(r'string "(<profile[\s\S]*?</profile>)"', proc.stdout)
        for blob in xml_blobs:
            unescaped = blob.replace('\\"', '"')
            name_m = re.search(r'<profile[^>]*\bname="([^"]+)"', unescaped)
            if not name_m:
                continue
            prof_name = name_m.group(1)
            lowered = (prof_name + " " + unescaped).lower()
            if any(tok in lowered for tok in ("caldav", "calendar", "google.calendars", "sync_calendars")):
                if 'enabled="false"' not in unescaped.lower():
                    profiles.append(prof_name)
    except Exception:
        pass
    return profiles


def trigger_buteo_sync() -> Dict[str, Any]:
    """Trigger Sailfish OS Buteo sync for active calendar accounts in a worker thread."""
    def _worker() -> None:
        if shutil.which("dbus-send") is None:
            _emit("syncFinished", {"ok": False, "count": 0, "error": "dbus-send unavailable"})
            return

        profiles = _list_buteo_calendar_profiles()
        if not profiles:
            _emit("syncFinished", {"ok": True, "count": 0, "profiles": []})
            return

        started: List[str] = []
        for prof in profiles:
            try:
                proc = subprocess.run(
                    [
                        "dbus-send",
                        "--session",
                        "--print-reply",
                        "--dest=com.meego.msyncd",
                        "/synchronizer",
                        "com.meego.msyncd.startSync",
                        f"string:{prof}",
                    ],
                    capture_output=True,
                    text=True,
                    timeout=6,
                )
                if proc.returncode == 0:
                    started.append(prof)
            except Exception:
                continue

        _emit("syncFinished", {"ok": True, "count": len(started), "profiles": started})

    threading.Thread(target=_worker, daemon=True).start()
    return {"ok": True, "started": True}


def _parse_semver(ver: str) -> Tuple[int, int, int, int, int]:
    cleaned = re.sub(r"^v", "", (ver or "").strip())
    if "-" in cleaned:
        core, pre_part = cleaned.split("-", 1)
    else:
        core, pre_part = cleaned, ""
    parts: List[int] = []
    for piece in core.split("."):
        try:
            parts.append(int(piece))
        except ValueError:
            parts.append(0)
    while len(parts) < 3:
        parts.append(0)
    if pre_part:
        pre_nums = [int(x) for x in re.findall(r"\d+", pre_part)]
        return (parts[0], parts[1], parts[2], 0, pre_nums[0] if pre_nums else 0)
    return (parts[0], parts[1], parts[2], 1, 0)


def _is_newer_version(latest: str, current: str) -> bool:
    return _parse_semver(latest) > _parse_semver(current)


def get_update_channel() -> Dict[str, str]:
    ch = "stable"
    try:
        if UPDATE_CHANNEL_FILE.is_file():
            raw = UPDATE_CHANNEL_FILE.read_text(encoding="utf-8", errors="ignore").strip().lower()
            if raw == "alpha":
                ch = "alpha"
    except OSError:
        pass
    repo = GITHUB_REPO_ALPHA if ch == "alpha" else GITHUB_REPO_STABLE
    return {"channel": ch, "repo": repo}


def set_update_channel(channel: str) -> Dict[str, str]:
    ch = "alpha" if str(channel or "").strip().lower() == "alpha" else "stable"
    _ensure_data_dir()
    UPDATE_CHANNEL_FILE.write_text(ch + "\n", encoding="utf-8")
    try:
        if UPDATE_META_FILE.is_file():
            UPDATE_META_FILE.unlink()
    except OSError:
        pass
    repo = GITHUB_REPO_ALPHA if ch == "alpha" else GITHUB_REPO_STABLE
    return {"ok": True, "channel": ch, "repo": repo}


def check_update(force: bool = False) -> Dict[str, Any]:
    """Check GitHub Releases (Stable or Alpha channel) for newer builds asynchronously."""
    def _worker() -> None:
        current = get_current_version()
        ch_info = get_update_channel()
        channel = ch_info["channel"]
        repo = ch_info["repo"]
        default_html = f"https://github.com/{repo}/releases"

        if not force:
            try:
                if UPDATE_META_FILE.is_file():
                    meta = json.loads(UPDATE_META_FILE.read_text(encoding="utf-8"))
                    if (
                        meta.get("channel") == channel
                        and time.time() - float(meta.get("checkedAt", 0)) < 6 * 3600
                    ):
                        return
            except Exception:
                pass

        api_url = (
            f"https://api.github.com/repos/{repo}/releases?per_page=5"
            if channel == "alpha"
            else f"https://api.github.com/repos/{repo}/releases/latest"
        )
        req = urllib.request.Request(
            api_url,
            headers={
                "Accept": "application/vnd.github+json",
                "User-Agent": f"Tech-Calendar/{current}",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=12) as resp:
                raw_data = json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            if exc.code == 404:
                _emit("updateCheckFinished", {
                    "ok": True,
                    "hasUpdate": False,
                    "channel": channel,
                    "repo": repo,
                    "currentVersion": current,
                    "latestVersion": current,
                    "htmlUrl": default_html,
                })
                return
            _emit("updateCheckFinished", {
                "ok": False,
                "channel": channel,
                "repo": repo,
                "currentVersion": current,
                "error": f"HTTP {exc.code}",
            })
            return
        except Exception as exc:
            _emit("updateCheckFinished", {
                "ok": False,
                "channel": channel,
                "repo": repo,
                "currentVersion": current,
                "error": str(exc),
            })
            return

        data: Optional[Dict[str, Any]] = None
        if isinstance(raw_data, list):
            for rel in raw_data:
                if isinstance(rel, dict) and not rel.get("draft"):
                    data = rel
                    break
        elif isinstance(raw_data, dict):
            data = raw_data

        if not data:
            _emit("updateCheckFinished", {
                "ok": True,
                "hasUpdate": False,
                "channel": channel,
                "repo": repo,
                "currentVersion": current,
                "latestVersion": current,
                "htmlUrl": default_html,
            })
            return

        tag = str(data.get("tag_name") or "").strip()
        latest_ver = re.sub(r"^v", "", tag) or current
        html_url = str(data.get("html_url") or default_html)
        notes = str(data.get("body") or "")
        download_url = ""
        sha256_url = ""

        for asset in data.get("assets") or []:
            name = str(asset.get("name") or "")
            url = str(asset.get("browser_download_url") or "")
            if name.endswith(".tar.gz") and APP_NAME in name:
                download_url = url
            elif name.endswith(".sha256") and APP_NAME in name:
                sha256_url = url

        _ensure_data_dir()
        try:
            UPDATE_META_FILE.write_text(
                json.dumps({
                    "checkedAt": time.time(),
                    "channel": channel,
                    "latestVersion": latest_ver,
                }),
                encoding="utf-8",
            )
        except Exception:
            pass

        _emit("updateCheckFinished", {
            "ok": True,
            "hasUpdate": _is_newer_version(latest_ver, current),
            "channel": channel,
            "repo": repo,
            "currentVersion": current,
            "latestVersion": latest_ver,
            "tag": tag,
            "notes": notes,
            "downloadUrl": download_url,
            "sha256Url": sha256_url,
            "htmlUrl": html_url,
        })

    threading.Thread(target=_worker, daemon=True).start()
    return {"ok": True}


def install_update(download_url: str, sha256_url: str, target_version: str) -> Dict[str, Any]:
    """Download, verify SHA-256, and extract a runtime update tarball."""
    def _worker() -> None:
        if not _update_lock.acquire(blocking=False):
            _emit("updateInstallFinished", {"ok": False, "error": "Update already running"})
            return
        tmp_dir: Optional[Path] = None
        try:
            if not download_url.startswith(ALLOWED_DL_PREFIXES):
                raise ValueError("Untrusted download URL")
            if sha256_url and not sha256_url.startswith(ALLOWED_DL_PREFIXES):
                raise ValueError("Untrusted SHA-256 URL")

            _ensure_data_dir()
            tmp_dir = USER_DATA_DIR / f".update_tmp_{int(time.time())}"
            tmp_dir.mkdir(parents=True, exist_ok=True)
            archive_path = tmp_dir / "release.tar.gz"

            _emit("updateInstallProgress", {"stageKey": "downloading"})
            req = urllib.request.Request(download_url, headers={"User-Agent": f"Tech-Calendar/{get_current_version()}"})
            with urllib.request.urlopen(req, timeout=30) as resp, archive_path.open("wb") as out:
                shutil.copyfileobj(resp, out)

            if sha256_url:
                _emit("updateInstallProgress", {"stageKey": "verifying"})
                req_sha = urllib.request.Request(sha256_url, headers={"User-Agent": f"Tech-Calendar/{get_current_version()}"})
                with urllib.request.urlopen(req_sha, timeout=15) as resp:
                    expected_raw = resp.read().decode("utf-8").strip()
                expected = expected_raw.split()[0].lower()
                actual = hashlib.sha256(archive_path.read_bytes()).hexdigest().lower()
                if actual != expected:
                    raise ValueError("SHA-256 checksum mismatch")

            _emit("updateInstallProgress", {"stageKey": "extracting"})
            staging_dir = tmp_dir / "staging"
            staging_dir.mkdir(parents=True, exist_ok=True)
            with tarfile.open(archive_path, "r:gz") as tf:
                for member in tf.getmembers():
                    member_path = (staging_dir / member.name).resolve()
                    if not str(member_path).startswith(str(staging_dir.resolve())):
                        raise ValueError("Unsafe path in archive")
                tf.extractall(staging_dir)

            root = staging_dir
            if not (root / "qml").is_dir():
                subdirs = [p for p in staging_dir.iterdir() if p.is_dir()]
                if len(subdirs) == 1 and (subdirs[0] / "qml").is_dir():
                    root = subdirs[0]

            if not (root / "qml").is_dir():
                raise ValueError("Archive does not contain qml/")

            new_runtime = USER_DATA_DIR / ".runtime_new"
            if new_runtime.exists():
                shutil.rmtree(new_runtime)
            shutil.copytree(root, new_runtime)
            if RUNTIME_DIR.exists():
                shutil.rmtree(RUNTIME_DIR)
            new_runtime.rename(RUNTIME_DIR)

            _emit("updateInstallFinished", {
                "ok": True,
                "installedVersion": target_version or get_current_version(),
            })
        except Exception as exc:
            _emit("updateInstallFinished", {"ok": False, "error": str(exc)})
        finally:
            if tmp_dir and tmp_dir.exists():
                shutil.rmtree(tmp_dir, ignore_errors=True)
            _update_lock.release()

    threading.Thread(target=_worker, daemon=True).start()
    return {"ok": True}
