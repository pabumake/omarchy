# App Setup Hooks

Hooks are executed by `bin/omarchy-setup` after package installation for each selected profile.

Conventions:
- Keep scripts idempotent.
- Respect `SETUP_DRY_RUN=1`.
- Keep secret handling out of this repository.
