# Private and Secrets Layout

## Intent

`omarchy-private` contains private package/config overlays for your laptops/workstations.

Sensitive information is stored separately in a private `.secrets` repository that is not tracked by this repo.

## Recommended Workflow

1. Keep this setup repo public/internal-safe.
2. Clone your private secrets repo outside this repo or mount it at runtime.
3. Pass its path to setup when needed:

```bash
bin/omarchy-setup --private --secrets-dir /path/to/.secrets
```

## Rules

- Never commit plaintext credentials, tokens, cookies, or key material here.
- Keep `.secrets/` ignored in the main repo.
- Prefer templates with env-var injection for app configs.
