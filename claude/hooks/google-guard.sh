#!/usr/bin/env bash
# PreToolUse guard for the claude.ai Gmail and Google Calendar connectors.
# An allowlist: a tool that is not named here is blocked, including any that
# Google adds later. Rules: ~/brain/PLAN.md, decisions 10 and 11.
#   Mail: read and write new drafts. Never send, delete, archive or relabel.
#   Calendar: read, and add entries to Walter's own calendar. Changing or
#   deleting an entry asks first. Never invite or answer for anyone.
# settings.json runs it with onFailure=block, so an error here blocks too.
set -euo pipefail
jq -c '
  def decide($d; $why): {hookSpecificOutput: {hookEventName: "PreToolUse",
    permissionDecision: $d, permissionDecisionReason: $why}};
  (.tool_input // {}) as $in
  | (.tool_name | sub("^mcp__claude_ai_"; "")) as $tool
  | ([$in.attendees, $in.attendeeEmails, $in.addedAttendees, $in.addedAttendeeEmails,
      $in.removedAttendeeEmails] | map(. // [] | length) | add) as $people
  | if $tool | IN("Gmail__search_threads", "Gmail__get_thread", "Gmail__get_message",
        "Gmail__list_drafts", "Gmail__get_draft", "Gmail__list_labels",
        "Gmail__download_gmail_attachment", "Gmail__create_draft",
        "Google_Calendar__list_calendars", "Google_Calendar__list_events",
        "Google_Calendar__search_events", "Google_Calendar__get_event",
        "Google_Calendar__suggest_time")
    then decide("allow"; "reading, or a new draft")
    elif $tool == "Gmail__update_draft" then decide("ask"; "This overwrites an existing draft.")
    elif ($tool | IN("Google_Calendar__create_event", "Google_Calendar__update_event")) and $people > 0
    then decide("deny"; "Never invite or remove people (brain PLAN.md, decision 11).")
    elif $tool == "Google_Calendar__create_event"
    then if ($in.calendarId // "primary") == "primary"
      then decide("allow"; "new entry on his own calendar")
      else decide("ask"; "This adds an entry to a calendar other than his primary one.") end
    elif $tool | IN("Google_Calendar__update_event", "Google_Calendar__delete_event")
    then decide("ask"; "This changes or deletes an existing calendar entry.")
    else decide("deny"; "Not on the allowlist in ~/nixos-config/claude/hooks/google-guard.sh.") end'
