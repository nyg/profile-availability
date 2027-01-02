# profile-availability

Watches a list of profile pages and records when each one goes online or offline. A profile counts as offline while its page shows a text you configure, and as online otherwise. Every change is appended to a per-profile log along with the profile's location, a screenshot is captured when a profile comes online, and each round's changes and errors can be emailed through [Resend](https://resend.com).

Nothing about the watched site is hardcoded: the URLs, the offline text, the selectors and the optional disclaimer page all live in the config file.

## How it works

Every 5 minutes the script starts Chrome through [SeleniumBase](https://github.com/seleniumbase/SeleniumBase)'s CDP mode and visits each URL in turn:

1. Load the page. If Chrome shows its own error page instead, for example without network access, the check fails with Chrome's error code, such as `DNS_PROBE_FINISHED_NXDOMAIN`.
2. If `[site.disclaimer]` is configured and its form shows up within 5 seconds, click the control whose label matches `button_label`, then wait up to 15 seconds for the form to go away.
3. If `ready_selector` is configured, wait up to 10 seconds for it to appear.
4. Read the page text (`document.body.innerText`, plus the text of every `text_selector` element) and normalize it: NFC, non-breaking spaces to spaces, whitespace collapsed, lowercase. If `offline_text` appears within 5 seconds the profile is offline, otherwise it is online.
5. If `location_selector` is configured, read the text of the first element it matches as the location, whether the profile is online or offline.

Each check prints a line such as `2026-09-19 16:28:53 alice → online (Paris)`, the location in parentheses only when one was found.

The profile name is the last path segment of its URL, so `https://example.com/profiles/alice` is `alice`.

## Requirements

- Python 3.11 or newer: `make` uses the first `python3` on `PATH`, unless you pass `PYTHON=/path/to/python3`
- Google Chrome or Chromium
- macOS or Linux

## Install

```bash
git clone https://github.com/nyg/profile-availability.git ~/.local/opt/profile-availability
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/profile-availability"
cp ~/.local/opt/profile-availability/config.example.toml "${XDG_CONFIG_HOME:-$HOME/.config}/profile-availability/config.toml"
chmod 600 "${XDG_CONFIG_HOME:-$HOME/.config}/profile-availability/config.toml"
```

Edit the copied `config.toml`, then create the `.venv` and start the checker in the foreground:

```bash
cd ~/.local/opt/profile-availability
make install
.venv/bin/python profile-availability.py
```

On `SIGTERM` the checker closes Chrome before exiting, even in the middle of a round, and skips that round's email.

### Always-on (Linux, e.g. a Raspberry Pi)

```bash
make install-service
```

This installs `requirements.txt` into the `.venv` and installs and starts a systemd user service. The checker then starts at boot, without a login (the target enables lingering for your user), and restarts if it crashes. It uses the XDG directories of the shell that ran `make install-service`, since the systemd user manager sets none. Its output goes to the journal.

`make status`, `make logs`, `make restart` and `make stop` manage it, and `make uninstall-service` removes it. To update, `git pull`, then `make install-service` again: it rebuilds the `.venv` with the current `python3`, reinstalls the requirements and restarts the service. Do the same after changing your Python version, before removing the old one, since the `.venv` links to the exact version it was built with.

## Configuration

The config file is `$XDG_CONFIG_HOME/profile-availability/config.toml` (`~/.config/profile-availability/config.toml` by default). See [config.example.toml](config.example.toml).

| Key | Required | Purpose |
| --- | --- | --- |
| `urls` | yes | Profile pages to watch |
| `site.offline_text` | yes | Text whose presence marks a profile as offline, matched case-insensitively after normalization |
| `site.ready_selector` | no | CSS selector to wait for before reading the page, so the text is not read before the profile has rendered |
| `site.text_selector` | no | CSS selector whose elements' text is read in addition to `document.body.innerText` |
| `site.location_selector` | no | CSS selector of the element holding the profile's location, read on every check. `:has()` works, so `div:has(> i.fa-map-marker-alt)` selects the element next to a map marker icon |
| `site.disclaimer.form_selector` | with `[site.disclaimer]` | A single CSS selector for an interstitial form shown before the profile, such as an age gate |
| `site.disclaimer.button_label` | with `[site.disclaimer]` | Label of the control that dismisses it, matched by prefix, then by substring, then by a page-wide text search |
| `resend.api_key` | for email | Resend API key |
| `resend.from` | for email | Sender, as `address` or `Name <address>` |
| `resend.to` | for email | One recipient, or a list |

Leave out `[site.disclaimer]` when the site has no interstitial. Leave out `[resend]` to run without email; the checker prints one warning at startup and keeps going.

The file holds the Resend API key, so keep it private (`chmod 600`) and outside the repository.

## Email

After each round the checker sends one email listing every profile whose status differs from the last recorded one, including profiles checked for the first time. The subject is always `Profile availability summary`, and the body gives each change with its time and, when found, the location. A round without changes sends nothing. A failed send is logged as `MAIL ERROR` and does not interrupt the checks.

Errors go out in a separate email with the subject `Profile availability errors`, one per round at most. It lists:

- each profile that could not be checked
- `checker`, when Chrome does not start or the checker crashes
- `email`, when the summary email could not be sent

An error that repeats round after round is emailed once, and again only if its text changes or if it comes back after a round without it. When the error email itself cannot be sent, for example without network access, the next round tries again if the error is still there. A missing or invalid config file is only logged.

`resend.from` must be an address on a domain you verified at [resend.com/domains](https://resend.com/domains). Without one, use `onboarding@resend.dev`: it only delivers to the email address of your Resend account.

## Files

| Path | Content |
| --- | --- |
| `$XDG_DATA_HOME/profile-availability/<profile>.txt` | One line per status change: `YYYY-MM-DD HH:MM:SS <status> <location>`, the location only when `location_selector` found one |
| `$XDG_DATA_HOME/profile-availability/<profile>.errors.txt` | One line per failed check |
| `$XDG_STATE_HOME/profile-availability/screenshots/` | Full-page PNG each time a profile comes online |
| `$XDG_STATE_HOME/profile-availability/debug/` | Page source saved on each failed check, unless the page did not load |
| `$XDG_STATE_HOME/profile-availability/reported-errors.json` | Errors already emailed and still occurring |
| `$XDG_STATE_HOME/profile-availability/browser/` | Chrome's user-data dir, reused each round so cookies and any bot-management clearance persist |

`XDG_DATA_HOME` defaults to `~/.local/share` and `XDG_STATE_HOME` to `~/.local/state`.

## License

[MIT](LICENSE)
