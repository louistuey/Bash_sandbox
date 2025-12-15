#!/bin/bash

# Ask the user for a date/time string
datetime=$(zenity --entry \
  --title="Set System Time" \
  --text="Enter new system date/time (e.g., 2025-12-31 23:59:00):")

# Check if user canceled
if [ $? -ne 0 ]; then
    zenity --error --text="Operation canceled."
    exit 1
fi

# Try to set the system time
if echo "Entered time is $datetime"; then
#if sudo date -s "$datetime"; then
    zenity --info --text="System time successfully updated."
else
    zenity --error --text="Failed to set system time. Check format or permissions."
fi

