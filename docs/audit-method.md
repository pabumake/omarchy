# Audit Method

## Source of Truth

Package history is derived from `/var/log/pacman.log`.

## Since-Install Baseline

Install start is auto-detected from the first `[ALPM] installed` event.

## What Counts as Change

Included:
- package install events
- package removal events

Excluded:
- version-only updates (upgrade churn)

## Reconciliation Data

Current explicit package sets:
- `pacman -Qqen` (repo)
- `pacman -Qqem` (AUR/foreign)

Config inventory scans:
- home dotfiles
- `~/.config` files (with volatile/sensitive path denylist)

## Report Artifacts

- machine-readable JSON files for automation.
- markdown summary for quick review.
