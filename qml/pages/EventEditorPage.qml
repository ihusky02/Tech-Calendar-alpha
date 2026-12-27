import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.calendar 1.0

Dialog {
    id: editorDialog

    property date initialDate: appWindow.selectedDate
    property int initialHour: -1
    property var sourceEvent: null
    property var sourceOccurrence: null
    property var draftData: null
    readonly property bool isDraftEditor: !sourceEvent && draftData !== null

    property date startDateTime: new Date()
    property date endDateTime: new Date()
    property string selectedCalendarUid: Calendar.defaultNotebook || ""
    property int reminderSeconds: appWindow.defaultReminderMinutes >= 0
                                  ? appWindow.defaultReminderMinutes * 60
                                  : -1

    // Recurrence state
    property int recurType: CalendarEvent.RecurOnce
    property int recurWeeklyDays: 0
    property string recurEndMode: "forever" // forever | duration | until_date
    property int recurDurationCount: 1
    property string recurDurationUnit: "months" // days | weeks | months | years
    property date recurEndDate: new Date()

    readonly property var reminderOptions: [
        { sec: -1, key: "reminder_none" },
        { sec: 0, key: "reminder_at_time" },
        { sec: 300, key: "reminder_5m" },
        { sec: 900, key: "reminder_15m" },
        { sec: 1800, key: "reminder_30m" },
        { sec: 3600, key: "reminder_1h" },
        { sec: 86400, key: "reminder_1d" }
    ]

    readonly property var repeatOptions: [
        { val: CalendarEvent.RecurOnce, key: "repeat_once" },
        { val: CalendarEvent.RecurDaily, key: "repeat_daily" },
        { val: CalendarEvent.RecurWeekly, key: "repeat_weekly" },
        { val: CalendarEvent.RecurBiweekly, key: "repeat_biweekly" },
        { val: CalendarEvent.RecurWeeklyByDays, key: "repeat_weekly_days" },
        { val: CalendarEvent.RecurMonthly, key: "repeat_monthly" },
        { val: CalendarEvent.RecurYearly, key: "repeat_yearly" }
    ]

    readonly property var weekdayDefs: [
        { flag: CalendarEvent.Monday, key: "weekday_mon_short" },
        { flag: CalendarEvent.Tuesday, key: "weekday_tue_short" },
        { flag: CalendarEvent.Wednesday, key: "weekday_wed_short" },
        { flag: CalendarEvent.Thursday, key: "weekday_thu_short" },
        { flag: CalendarEvent.Friday, key: "weekday_fri_short" },
        { flag: CalendarEvent.Saturday, key: "weekday_sat_short" },
        { flag: CalendarEvent.Sunday, key: "weekday_sun_short" }
    ]

    readonly property var repeatEndOptions: [
        { id: "forever", key: "repeat_end_forever" },
        { id: "duration", key: "repeat_end_duration" },
        { id: "until_date", key: "repeat_end_until_date" }
    ]

    readonly property var durationUnitOptions: [
        { id: "days", key: "unit_days" },
        { id: "weeks", key: "unit_weeks" },
        { id: "months", key: "unit_months" },
        { id: "years", key: "unit_years" }
    ]

    allowedOrientations: Orientation.All
    canAccept: titleField.text.trim().length > 0

    NotebookModel {
        id: notebooks
        onRowsInserted: editorDialog.resolveWritableCalendar()
        onModelReset: editorDialog.resolveWritableCalendar()
    }

    // Off-screen Repeater mirroring NotebookModel so we can resolve a writable calendar
    // even before the user ever opens calendarCombo's lazy ContextMenu
    Item {
        visible: false
        width: 0
        height: 0
        Repeater {
            id: notebookTracker
            model: notebooks
            delegate: Item {
                visible: false
                width: 0
                height: 0
                readonly property string nbUid: model.uid || ""
                readonly property string nbName: model.name || ""
                readonly property bool nbReadOnly: !!model.isReadOnly
                readonly property bool nbDefault: !!model.isDefault
                Component.onCompleted: editorDialog.resolveWritableCalendar()
                onNbUidChanged: editorDialog.resolveWritableCalendar()
                onNbReadOnlyChanged: editorDialog.resolveWritableCalendar()
                onNbDefaultChanged: editorDialog.resolveWritableCalendar()
            }
        }
    }

    function resolveWritableCalendar() {
        var count = notebookTracker.count
        var currentValidIdx = -1
        var defaultWritableIdx = -1
        var firstWritableIdx = -1

        for (var i = 0; i < count; i++) {
            var it = notebookTracker.itemAt(i)
            if (!it || !it.nbUid) continue
            if (!it.nbReadOnly) {
                if (firstWritableIdx < 0) firstWritableIdx = i
                if (it.nbDefault && defaultWritableIdx < 0) defaultWritableIdx = i
                if (selectedCalendarUid && it.nbUid === selectedCalendarUid) {
                    currentValidIdx = i
                }
            }
        }

        if (currentValidIdx >= 0) {
            if (calendarCombo.currentIndex !== currentValidIdx) {
                calendarCombo.currentIndex = currentValidIdx
            }
            return
        }

        var chosenIdx = defaultWritableIdx >= 0 ? defaultWritableIdx : firstWritableIdx
        if (chosenIdx >= 0) {
            var chosen = notebookTracker.itemAt(chosenIdx)
            selectedCalendarUid = chosen.nbUid
            calendarCombo.currentIndex = chosenIdx
        } else if (!selectedCalendarUid && Calendar.defaultNotebook) {
            selectedCalendarUid = Calendar.defaultNotebook
        }
    }

    function dayFlagForDate(d) {
        var jsDay = d ? new Date(d).getDay() : (new Date()).getDay()
        switch (jsDay) {
        case 1: return CalendarEvent.Monday
        case 2: return CalendarEvent.Tuesday
        case 3: return CalendarEvent.Wednesday
        case 4: return CalendarEvent.Thursday
        case 5: return CalendarEvent.Friday
        case 6: return CalendarEvent.Saturday
        case 0: return CalendarEvent.Sunday
        default: return CalendarEvent.Monday
        }
    }

    function computeDurationEndDate(startDt, countVal, unitId) {
        var n = Math.max(1, parseInt(countVal, 10) || 1)
        var d = new Date(startDt.getFullYear(), startDt.getMonth(), startDt.getDate(), 23, 59, 59, 0)
        if (unitId === "days") {
            d.setDate(d.getDate() + Math.max(0, n - 1))
        } else if (unitId === "weeks") {
            d.setDate(d.getDate() + n * 7 - 1)
        } else if (unitId === "months") {
            d.setMonth(d.getMonth() + n)
        } else if (unitId === "years") {
            d.setFullYear(d.getFullYear() + n)
        }
        return d
    }

    function effectiveRecurEndDate() {
        if (recurEndMode === "duration") {
            return computeDurationEndDate(startDateTime, recurDurationCount, recurDurationUnit)
        }
        var d = new Date(recurEndDate.getFullYear(), recurEndDate.getMonth(), recurEndDate.getDate(), 23, 59, 59, 0)
        if (d.getTime() < startDateTime.getTime()) {
            d = new Date(startDateTime.getFullYear(), startDateTime.getMonth(), startDateTime.getDate(), 23, 59, 59, 0)
        }
        return d
    }

    function defaultDurationUnitForRecur(rType) {
        if (rType === CalendarEvent.RecurDaily) return "days"
        if (rType === CalendarEvent.RecurWeekly || rType === CalendarEvent.RecurBiweekly || rType === CalendarEvent.RecurWeeklyByDays) return "weeks"
        if (rType === CalendarEvent.RecurMonthly) return "months"
        if (rType === CalendarEvent.RecurYearly) return "years"
        return "months"
    }

    function initFromInputs() {
        if (sourceEvent) {
            titleField.text = sourceEvent.displayLabel || ""
            locationField.text = sourceEvent.location || ""
            descriptionField.text = sourceEvent.description || ""
            allDaySwitch.checked = !!sourceEvent.allDay
            var st = (sourceOccurrence && sourceOccurrence.startTime) ? sourceOccurrence.startTime : sourceEvent.startTime
            var en = (sourceOccurrence && sourceOccurrence.endTime) ? sourceOccurrence.endTime : sourceEvent.endTime
            startDateTime = st ? new Date(st) : new Date()
            endDateTime = en ? new Date(en) : new Date(startDateTime.getTime() + 60 * 60 * 1000)
            if (sourceEvent.calendarUid) selectedCalendarUid = sourceEvent.calendarUid
            if (sourceEvent.reminder !== undefined) reminderSeconds = sourceEvent.reminder
            if (sourceEvent.recur !== undefined) recurType = sourceEvent.recur
            if (sourceEvent.recurWeeklyDays !== undefined && sourceEvent.recurWeeklyDays > 0) {
                recurWeeklyDays = sourceEvent.recurWeeklyDays
            } else {
                recurWeeklyDays = dayFlagForDate(startDateTime)
            }
            if (sourceEvent.hasRecurEndDate && sourceEvent.recurEndDate && !isNaN(new Date(sourceEvent.recurEndDate).getTime())) {
                recurEndMode = "until_date"
                recurEndDate = new Date(sourceEvent.recurEndDate)
            } else {
                recurEndMode = "forever"
                recurEndDate = computeDurationEndDate(startDateTime, 1, "months")
            }
        } else if (draftData) {
            titleField.text = draftData.title || ""
            locationField.text = draftData.location || ""
            descriptionField.text = draftData.description || ""
            allDaySwitch.checked = !!draftData.allDay
            if (draftData.hasStart && draftData.startYear > 0 && draftData.startMonth > 0 && draftData.startDay > 0) {
                startDateTime = new Date(
                    draftData.startYear,
                    draftData.startMonth - 1,
                    draftData.startDay,
                    draftData.startHour || 0,
                    draftData.startMinute || 0,
                    0, 0
                )
                if (draftData.hasEnd && draftData.endYear > 0 && draftData.endMonth > 0 && draftData.endDay > 0) {
                    endDateTime = new Date(
                        draftData.endYear,
                        draftData.endMonth - 1,
                        draftData.endDay,
                        draftData.endHour || 0,
                        draftData.endMinute || 0,
                        0, 0
                    )
                } else {
                    endDateTime = new Date(startDateTime.getTime() + 60 * 60 * 1000)
                }
            } else {
                var nowDraft = new Date()
                var baseDraft = appWindow.startOfDay(initialDate)
                var nextHourDraft = (initialHour >= 0 && initialHour <= 23) ? initialHour : (nowDraft.getHours() + 1)
                if (nextHourDraft > 23) nextHourDraft = 9
                baseDraft.setHours(nextHourDraft, 0, 0, 0)
                startDateTime = baseDraft
                endDateTime = new Date(baseDraft.getTime() + 60 * 60 * 1000)
            }
            if (draftData.reminderSeconds !== undefined && Number(draftData.reminderSeconds) >= -1) {
                reminderSeconds = Number(draftData.reminderSeconds)
            }
            recurType = CalendarEvent.RecurOnce
            recurWeeklyDays = dayFlagForDate(startDateTime)
            recurEndMode = "forever"
            recurEndDate = computeDurationEndDate(startDateTime, 1, "months")
        } else {
            var now = new Date()
            var base = appWindow.startOfDay(initialDate)
            var nextHour = (initialHour >= 0 && initialHour <= 23) ? initialHour : (now.getHours() + 1)
            if (nextHour > 23) nextHour = 9
            base.setHours(nextHour, 0, 0, 0)
            startDateTime = base
            endDateTime = new Date(base.getTime() + 60 * 60 * 1000)
            recurType = CalendarEvent.RecurOnce
            recurWeeklyDays = dayFlagForDate(startDateTime)
            recurEndMode = "forever"
            recurEndDate = computeDurationEndDate(startDateTime, 1, "months")
        }
        syncCombos()
        resolveWritableCalendar()
    }

    function syncCombos() {
        var rIdx = 0
        for (var i = 0; i < reminderOptions.length; i++) {
            if (reminderOptions[i].sec === reminderSeconds) {
                rIdx = i
                break
            }
        }
        reminderCombo.currentIndex = rIdx

        var repIdx = 0
        for (var j = 0; j < repeatOptions.length; j++) {
            if (repeatOptions[j].val === recurType) {
                repIdx = j
                break
            }
        }
        repeatCombo.currentIndex = repIdx

        var endIdx = 0
        for (var k = 0; k < repeatEndOptions.length; k++) {
            if (repeatEndOptions[k].id === recurEndMode) {
                endIdx = k
                break
            }
        }
        repeatEndCombo.currentIndex = endIdx

        var uIdx = 0
        for (var u = 0; u < durationUnitOptions.length; u++) {
            if (durationUnitOptions[u].id === recurDurationUnit) {
                uIdx = u
                break
            }
        }
        durationUnitCombo.currentIndex = uIdx
    }

    function openDatePicker(isStart) {
        var current = isStart ? startDateTime : endDateTime
        var dlg = pageStack.push("Sailfish.Silica.DatePickerDialog", {
            date: current
        })
        dlg.accepted.connect(function() {
            var updated = new Date(
                dlg.year, dlg.month - 1, dlg.day,
                current.getHours(), current.getMinutes(), 0, 0
            )
            if (isStart) {
                var durationMs = Math.max(30 * 60 * 1000, endDateTime.getTime() - startDateTime.getTime())
                startDateTime = updated
                if (endDateTime.getTime() <= startDateTime.getTime()) {
                    endDateTime = new Date(startDateTime.getTime() + durationMs)
                }
                if (recurWeeklyDays === 0) {
                    recurWeeklyDays = dayFlagForDate(startDateTime)
                }
                if (recurEndDate.getTime() < startDateTime.getTime()) {
                    recurEndDate = computeDurationEndDate(startDateTime, 1, "months")
                }
            } else {
                endDateTime = updated
                if (endDateTime.getTime() < startDateTime.getTime()) {
                    startDateTime = new Date(endDateTime.getTime() - 60 * 60 * 1000)
                }
            }
        })
    }

    function openRecurEndDatePicker() {
        var base = recurEndDate.getTime() >= startDateTime.getTime()
                   ? recurEndDate
                   : computeDurationEndDate(startDateTime, 1, "months")
        var dlg = pageStack.push("Sailfish.Silica.DatePickerDialog", {
            date: base
        })
        dlg.accepted.connect(function() {
            var picked = new Date(dlg.year, dlg.month - 1, dlg.day, 23, 59, 59, 0)
            if (picked.getTime() < startDateTime.getTime()) {
                picked = new Date(startDateTime.getFullYear(), startDateTime.getMonth(), startDateTime.getDate(), 23, 59, 59, 0)
            }
            recurEndDate = picked
        })
    }

    function openTimePicker(isStart) {
        var current = isStart ? startDateTime : endDateTime
        var dlg = pageStack.push("Sailfish.Silica.TimePickerDialog", {
            hour: current.getHours(),
            minute: current.getMinutes(),
            hourMode: appWindow.use24HourFormat ? DateTime.TwentyFourHours : DateTime.TwelveHours
        })
        dlg.accepted.connect(function() {
            var updated = new Date(
                current.getFullYear(), current.getMonth(), current.getDate(),
                dlg.hour, dlg.minute, 0, 0
            )
            if (isStart) {
                var durationMs = Math.max(30 * 60 * 1000, endDateTime.getTime() - startDateTime.getTime())
                startDateTime = updated
                if (endDateTime.getTime() <= startDateTime.getTime()) {
                    endDateTime = new Date(startDateTime.getTime() + durationMs)
                }
            } else {
                endDateTime = updated
                if (endDateTime.getTime() < startDateTime.getTime()) {
                    endDateTime = new Date(startDateTime.getTime() + 30 * 60 * 1000)
                }
            }
        })
    }

    onAccepted: {
        try {
            resolveWritableCalendar()
            var targetCalUid = selectedCalendarUid || Calendar.defaultNotebook || ""
            if (!targetCalUid) {
                appWindow.toastMessage(appWindow.tr("event_no_writable_calendar"))
                return
            }

            var mod = sourceEvent
                      ? Calendar.createModification(sourceEvent)
                      : Calendar.createNewEvent()
            if (!mod) {
                appWindow.toastMessage(appWindow.tr("event_save_failed"))
                return
            }

            mod.displayLabel = titleField.text.trim()
            mod.location = locationField.text.trim()
            mod.description = descriptionField.text.trim()
            mod.allDay = allDaySwitch.checked
            mod.calendarUid = targetCalUid
            mod.reminder = reminderSeconds

            var saveStart = new Date(startDateTime.getTime())
            var saveEnd = new Date(endDateTime.getTime())
            if (allDaySwitch.checked) {
                saveStart = new Date(saveStart.getFullYear(), saveStart.getMonth(), saveStart.getDate(), 0, 0, 0, 0)
                saveEnd = new Date(saveEnd.getFullYear(), saveEnd.getMonth(), saveEnd.getDate(), 0, 0, 0, 0)
                if (saveEnd.getTime() < saveStart.getTime()) {
                    saveEnd = new Date(saveStart.getTime())
                }
            } else if (saveEnd.getTime() <= saveStart.getTime()) {
                saveEnd = new Date(saveStart.getTime() + 30 * 60 * 1000)
            }

            mod.setStartTime(saveStart, Qt.LocalTime)
            mod.setEndTime(saveEnd, Qt.LocalTime)

            // Apply recurrence rules & optional end period
            mod.recur = recurType
            if (recurType === CalendarEvent.RecurWeeklyByDays) {
                var daysMask = recurWeeklyDays > 0 ? recurWeeklyDays : dayFlagForDate(saveStart)
                mod.recurWeeklyDays = daysMask
            }
            if (recurType !== CalendarEvent.RecurOnce) {
                if (recurEndMode === "forever") {
                    mod.unsetRecurEndDate()
                } else {
                    mod.setRecurEndDate(effectiveRecurEndDate())
                }
            } else {
                mod.unsetRecurEndDate()
            }

            mod.save()
            appWindow.toastMessage(appWindow.tr("event_saved"))
        } catch (err) {
            appWindow.toastMessage(appWindow.tr("event_save_failed") + ": " + String(err))
        }
    }

    Component.onCompleted: initFromInputs()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: formCol.height + Theme.paddingLarge

        Column {
            id: formCol
            width: parent.width
            spacing: Theme.paddingSmall

            DialogHeader {
                title: sourceEvent ? appWindow.tr("edit_event") : appWindow.tr("new_event")
                acceptText: sourceEvent ? appWindow.tr("save") : appWindow.tr("create")
                cancelText: appWindow.tr("cancel")
            }

            // Human-in-the-loop source banner for incoming TechSuite / .ics drafts
            Rectangle {
                visible: editorDialog.isDraftEditor
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                height: draftBannerCol.height + Theme.paddingMedium * 2
                radius: Theme.paddingSmall
                color: Theme.rgba(Theme.highlightBackgroundColor, Theme.highlightBackgroundOpacity * 0.55)
                border.width: 1
                border.color: Theme.rgba(Theme.highlightColor, 0.35)

                Column {
                    id: draftBannerCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: Theme.paddingMedium
                        rightMargin: Theme.paddingMedium
                    }
                    spacing: Theme.paddingSmall / 2

                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.highlightColor
                        text: editorDialog.draftData
                              ? appWindow.trFmt("draft_from_app", {
                                    source: appWindow.formatDraftSource(
                                        editorDialog.draftData.sourceApp,
                                        editorDialog.draftData.sourceLabel
                                    )
                                })
                              : ""
                    }

                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: appWindow.tr("draft_review_hint")
                    }

                    Label {
                        visible: editorDialog.draftData && (editorDialog.draftData.totalEvents || 1) > 1
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryHighlightColor
                        text: editorDialog.draftData
                              ? appWindow.trFmt("ics_multi_event_note", {
                                    count: editorDialog.draftData.totalEvents
                                })
                              : ""
                    }
                }
            }

            TextField {
                id: titleField
                width: parent.width
                label: appWindow.tr("event_title_label")
                placeholderText: appWindow.tr("event_title_placeholder")
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: locationField.focus = true
            }

            TextSwitch {
                id: allDaySwitch
                text: appWindow.tr("all_day")
            }

            ValueButton {
                label: appWindow.tr("event_start_date")
                value: Qt.formatDate(editorDialog.startDateTime, "ddd, d MMM yyyy")
                onClicked: editorDialog.openDatePicker(true)
            }

            ValueButton {
                visible: !allDaySwitch.checked
                label: appWindow.tr("event_start_time")
                value: appWindow.formatTime(editorDialog.startDateTime)
                onClicked: editorDialog.openTimePicker(true)
            }

            ValueButton {
                label: appWindow.tr("event_end_date")
                value: Qt.formatDate(editorDialog.endDateTime, "ddd, d MMM yyyy")
                onClicked: editorDialog.openDatePicker(false)
            }

            ValueButton {
                visible: !allDaySwitch.checked
                label: appWindow.tr("event_end_time")
                value: appWindow.formatTime(editorDialog.endDateTime)
                onClicked: editorDialog.openTimePicker(false)
            }

            // Recurrence / Repeat controls
            ComboBox {
                id: repeatCombo
                label: appWindow.tr("event_repeat_label")
                menu: ContextMenu {
                    Repeater {
                        model: editorDialog.repeatOptions
                        delegate: MenuItem {
                            text: appWindow.tr(modelData.key)
                            onClicked: {
                                editorDialog.recurType = modelData.val
                                if (modelData.val === CalendarEvent.RecurWeeklyByDays && editorDialog.recurWeeklyDays === 0) {
                                    editorDialog.recurWeeklyDays = editorDialog.dayFlagForDate(editorDialog.startDateTime)
                                }
                                if (modelData.val !== CalendarEvent.RecurOnce) {
                                    editorDialog.recurDurationUnit = editorDialog.defaultDurationUnitForRecur(modelData.val)
                                    editorDialog.syncCombos()
                                }
                            }
                        }
                    }
                }
            }

            // Weekday selector (when RecurWeeklyByDays is chosen)
            Column {
                visible: editorDialog.recurType === CalendarEvent.RecurWeeklyByDays
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                spacing: Theme.paddingSmall

                Label {
                    text: appWindow.tr("repeat_weekdays_label")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingSmall / 2

                    Repeater {
                        model: editorDialog.weekdayDefs
                        delegate: BackgroundItem {
                            readonly property bool selected: (editorDialog.recurWeeklyDays & modelData.flag) !== 0
                            width: Math.floor((parent.width - Theme.paddingSmall * 3) / 7)
                            height: Theme.itemSizeExtraSmall

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: parent.selected
                                       ? Theme.rgba(Theme.highlightBackgroundColor, 0.55)
                                       : Theme.rgba(Theme.primaryColor, 0.08)
                                border.width: 1
                                border.color: parent.selected
                                              ? Theme.highlightColor
                                              : Theme.rgba(Theme.primaryColor, 0.2)
                            }

                            Label {
                                anchors.centerIn: parent
                                text: appWindow.tr(modelData.key)
                                font.pixelSize: Theme.fontSizeExtraSmall
                                font.bold: parent.selected
                                color: parent.selected ? Theme.highlightColor : Theme.primaryColor
                            }

                            onClicked: {
                                if (selected) {
                                    var nextMask = editorDialog.recurWeeklyDays & (~modelData.flag)
                                    if (nextMask !== 0) {
                                        editorDialog.recurWeeklyDays = nextMask
                                    }
                                } else {
                                    editorDialog.recurWeeklyDays = editorDialog.recurWeeklyDays | modelData.flag
                                }
                            }
                        }
                    }
                }
            }

            // Repeat duration / end mode (visible for any repeating event)
            ComboBox {
                id: repeatEndCombo
                visible: editorDialog.recurType !== CalendarEvent.RecurOnce
                label: appWindow.tr("repeat_end_label")
                menu: ContextMenu {
                    Repeater {
                        model: editorDialog.repeatEndOptions
                        delegate: MenuItem {
                            text: appWindow.tr(modelData.key)
                            onClicked: {
                                editorDialog.recurEndMode = modelData.id
                                if (modelData.id === "until_date" && editorDialog.recurEndDate.getTime() < editorDialog.startDateTime.getTime()) {
                                    editorDialog.recurEndDate = editorDialog.computeDurationEndDate(
                                        editorDialog.startDateTime,
                                        editorDialog.recurDurationCount,
                                        editorDialog.recurDurationUnit
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // Custom period length + unit (days / weeks / months / years)
            Column {
                visible: editorDialog.recurType !== CalendarEvent.RecurOnce && editorDialog.recurEndMode === "duration"
                width: parent.width
                spacing: Theme.paddingSmall / 2

                TextField {
                    id: durationCountField
                    width: parent.width
                    label: appWindow.tr("repeat_duration_count_label")
                    placeholderText: "1"
                    text: String(editorDialog.recurDurationCount)
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: IntValidator { bottom: 1; top: 999 }
                    EnterKey.iconSource: "image://theme/icon-m-enter-close"
                    EnterKey.onClicked: focus = false
                    onTextChanged: {
                        var v = parseInt(text, 10)
                        if (!isNaN(v) && v >= 1 && v <= 999) {
                            editorDialog.recurDurationCount = v
                        }
                    }
                }

                ComboBox {
                    id: durationUnitCombo
                    label: appWindow.tr("repeat_duration_unit_label")
                    menu: ContextMenu {
                        Repeater {
                            model: editorDialog.durationUnitOptions
                            delegate: MenuItem {
                                text: appWindow.tr(modelData.key)
                                onClicked: editorDialog.recurDurationUnit = modelData.id
                            }
                        }
                    }
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - Theme.horizontalPageMargin * 2
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                    text: appWindow.trFmt("repeat_until_preview", {
                        date: Qt.formatDate(
                            editorDialog.computeDurationEndDate(
                                editorDialog.startDateTime,
                                editorDialog.recurDurationCount,
                                editorDialog.recurDurationUnit
                            ),
                            "ddd, d MMM yyyy"
                        )
                    })
                }
            }

            // Explicit end date picker
            ValueButton {
                visible: editorDialog.recurType !== CalendarEvent.RecurOnce && editorDialog.recurEndMode === "until_date"
                label: appWindow.tr("repeat_until_date_label")
                value: Qt.formatDate(editorDialog.recurEndDate, "ddd, d MMM yyyy")
                onClicked: editorDialog.openRecurEndDatePicker()
            }

            ComboBox {
                id: calendarCombo
                label: appWindow.tr("event_calendar_label")
                menu: ContextMenu {
                    Repeater {
                        model: notebooks
                        delegate: MenuItem {
                            enabled: !model.isReadOnly
                            text: model.name + (model.isReadOnly ? " (" + appWindow.tr("read_only_badge") + ")" : "")
                            onClicked: editorDialog.selectedCalendarUid = model.uid
                        }
                    }
                }
            }

            ComboBox {
                id: reminderCombo
                label: appWindow.tr("event_reminder_label")
                menu: ContextMenu {
                    Repeater {
                        model: editorDialog.reminderOptions
                        delegate: MenuItem {
                            text: appWindow.tr(modelData.key)
                            onClicked: editorDialog.reminderSeconds = modelData.sec
                        }
                    }
                }
            }

            TextField {
                id: locationField
                width: parent.width
                label: appWindow.tr("event_location_label")
                placeholderText: appWindow.tr("event_location_placeholder")
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: descriptionField.focus = true
            }

            TextArea {
                id: descriptionField
                width: parent.width
                label: appWindow.tr("event_description_label")
                placeholderText: appWindow.tr("event_description_placeholder")
            }
        }

        VerticalScrollDecorator {}
    }
}
