use framework "Foundation"
use scripting additions

-- Inputs are arguments, never interpolated into AppleScript source.
on run argv
    set marker to "[sidex:" & item 1 of argv & "]"
    set taskName to (item 2 of argv) & " — " & (item 3 of argv)
    set taskNote to "Срок профиля: " & item 3 of argv & return & "Повторно установите приложение через sidex." & return & marker
    set alarmTime to (current application's NSDate's dateWithTimeIntervalSince1970:((item 4 of argv) as real)) as date
    tell application "Reminders"
        with timeout of 20 seconds
            try
                set foundTasks to every reminder whose body contains marker
            on error number -609
                -- The first Apple event can race a cold launch of Reminders.
                my startReminders()
                set foundTasks to every reminder whose body contains marker
            end try
            if (count of foundTasks) is 0 then
                make new reminder at end of reminders of default list with properties {name:taskName, body:taskNote, due date:alarmTime, remind me date:alarmTime}
            else
                set targetTask to item 1 of foundTasks
                set properties of targetTask to {name:taskName, body:taskNote, completed:false, due date:alarmTime, remind me date:alarmTime}
            end if
        end timeout
    end tell
    return ""
end run

on startReminders()
    do shell script "/usr/bin/open -g -a Reminders"
    delay 2
end startReminders
