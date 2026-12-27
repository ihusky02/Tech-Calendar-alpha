%define debug_package %{nil}
%global __os_install_post %{nil}
%global _binaries_in_noarch_packages_terminate_build 0

Name:       harbour-tech-calendar
Summary:    Native modern Sailfish OS calendar application
Version:    %{?_pkg_version:%{_pkg_version}}%{!?_pkg_version:0.1.3~alpha.1}
Release:    1
License:    GPL-3.0-or-later
URL:        https://github.com/ihusky02/Tech-Calendar
Source0:    %{name}-%{version}.tar.gz
BuildArch:  noarch
AutoReqProv: no

Provides:   tech.calendar.com.pl
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   libsailfishapp-launcher
Requires:   pyotherside-qml-plugin-python3-qt5 >= 1.5
Requires:   nemo-qml-plugin-calendar-qt5
Requires:   nemo-qml-plugin-dbus-qt5
Requires:   python3-dbus

%description
Tech-Calendar is a native, modern Sailfish OS calendar application built on
Sailfish Silica and org.nemomobile.calendar (mKCal), offering Agenda, Month,
3-Day/Week, and Day views, full recurring events with custom repeat periods,
two-way Buteo sync for Google Calendar and CalDAV accounts, native reminders,
and unified Sailfish OS Settings -> System -> TechApps integration.

%prep
%setup -q -n %{name}-%{version}

%build
# Pure QML + Python 3 (no compilation required)

%install
rm -rf %{buildroot}
mkdir -p \
    %{buildroot}%{_datadir}/%{name}/qml \
    %{buildroot}%{_datadir}/%{name}/python \
    %{buildroot}%{_datadir}/applications \
    %{buildroot}%{_datadir}/dbus-1/services

cp -a qml/* %{buildroot}%{_datadir}/%{name}/qml/
cp -a python/* %{buildroot}%{_datadir}/%{name}/python/
install -m 0644 VERSION %{buildroot}%{_datadir}/%{name}/VERSION
if [ -f uninstall.sh ]; then
    install -m 0755 uninstall.sh %{buildroot}%{_datadir}/%{name}/uninstall.sh
fi
if [ -f sailjail/TechSuite.permission ]; then
    mkdir -p %{buildroot}%{_datadir}/%{name}/sailjail
    install -m 0644 sailjail/TechSuite.permission %{buildroot}%{_datadir}/%{name}/sailjail/TechSuite.permission
fi
if [ -d techapps-settings ]; then
    cp -a techapps-settings %{buildroot}%{_datadir}/%{name}/techapps-settings
    chmod 0755 %{buildroot}%{_datadir}/%{name}/techapps-settings/install-techapps-hub.sh
fi

install -m 0644 %{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
install -m 0644 dbus/org.techsuite.Calendar.service %{buildroot}%{_datadir}/dbus-1/services/org.techsuite.Calendar.service

for sz in 86 108 128 172; do
    if [ -f icons/%{name}-${sz}.png ]; then
        mkdir -p %{buildroot}%{_datadir}/icons/hicolor/${sz}x${sz}/apps
        install -m 0644 icons/%{name}-${sz}.png %{buildroot}%{_datadir}/icons/hicolor/${sz}x${sz}/apps/%{name}.png
    fi
done

%post
# Deploy shared TechSuite Sailjail permission without RPM cross-package file conflicts
if [ -f %{_datadir}/%{name}/sailjail/TechSuite.permission ]; then
    mkdir -p /etc/sailjail/permissions
    install -m 0644 %{_datadir}/%{name}/sailjail/TechSuite.permission /etc/sailjail/permissions/TechSuite.permission
fi

# Register Tech-Calendar plugin and install/upgrade shared TechApps Settings Hub
if [ -f %{_datadir}/%{name}/techapps-settings/install-techapps-hub.sh ]; then
    sh %{_datadir}/%{name}/techapps-settings/install-techapps-hub.sh %{_datadir}/%{name}/techapps-settings >/dev/null 2>&1 || true
fi

# Clear any older user-runtime override on RPM upgrade
for h in /home/defaultuser /home/nemo; do
    [ -d "$h/.local/share/%{name}/runtime" ] && rm -rf "$h/.local/share/%{name}/runtime" || true
done

update-desktop-database %{_datadir}/applications >/dev/null 2>&1 || true
gtk-update-icon-cache -f %{_datadir}/icons/hicolor >/dev/null 2>&1 || true

%postun
if [ "$1" -eq 0 ]; then
    APPS_D="/usr/share/techapps-settings/apps.d"
    rm -f \
        "${APPS_D}/30-tech-calendar.json" \
        "${APPS_D}/TechCalendarSettingsPage.qml" \
        "${APPS_D}/techcalendar_settings_helper.py" \
        "${APPS_D}/__pycache__/techcalendar_settings_helper"*.pyc 2>/dev/null || true
    if [ -d "${APPS_D}" ] && ! ls "${APPS_D}"/*.json >/dev/null 2>&1; then
        rm -rf /usr/share/techapps-settings /usr/share/jolla-settings/entries/techapps.json 2>/dev/null || true
    fi
    if [ ! -d /usr/share/harbour-tech-message ] && [ ! -d /usr/share/harbour-tech-web ]; then
        rm -f /etc/sailjail/permissions/TechSuite.permission 2>/dev/null || true
    fi
fi
update-desktop-database %{_datadir}/applications >/dev/null 2>&1 || true
gtk-update-icon-cache -f %{_datadir}/icons/hicolor >/dev/null 2>&1 || true

%files
%defattr(-,root,root,-)
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/dbus-1/services/org.techsuite.Calendar.service
%{_datadir}/icons/hicolor/*/apps/%{name}.png
