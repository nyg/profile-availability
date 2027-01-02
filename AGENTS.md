# AGENTS.md

Guidance for AI coding agents working in this repo. Keep it accurate: update it when the behavior or conventions below change.

## What this is

A single-file Python checker, `profile-availability.py`, that loops forever: every `CHECK_INTERVAL` seconds it opens each configured profile URL in Chrome through SeleniumBase's CDP driver, decides `online` or `offline` from the page text, reads the location, records changes, and emails each round's changes as one digest, and its errors as another email, through the Resend REST API. [README.md](README.md) documents the user-facing behavior, config keys and files.

## Run

```bash
make install
XDG_CONFIG_HOME=/some/scratch/config XDG_DATA_HOME=/some/scratch/data XDG_STATE_HOME=/some/scratch/state .venv/bin/python profile-availability.py
```

`make install` rebuilds `.venv` from scratch with the first `python3` on `PATH`, whichever tool provides it. It asks that interpreter for `os.path.realpath(sys.executable)`, which sees through the shims and alias directories of version managers such as pyenv or mise, so the `.venv` stays on the exact version it was built with. Over SSH or from cron, `PATH` may lack the version manager and lead to the system Python: run it in a login shell (`zsh -lc`) or pass `PYTHON=`. Point the three XDG variables at a scratch directory to avoid touching the user's real config, status history and screenshots. There is no test suite; CI (`.github/workflows/ci.yml`) only installs the requirements and imports the checker. Config loading and mail sending can be exercised without Chrome by stubbing the `seleniumbase` modules in `sys.modules` before importing the script, and by pointing `RESEND_ENDPOINT` at a local HTTP server.

## Conventions

**No site-specific strings in the repo.** The URLs, the offline text, every CSS selector that depends on the watched site (including `location_selector`), and the disclaimer button label come from `config.toml`. Keep the code generic, and keep `config.example.toml` on placeholder values (`example.com`, generic selectors). The only built-in selectors are the generic disclaimer controls in `DISCLAIMER_CONTROLS`.

**Standard library only, apart from SeleniumBase.** The config is TOML read with `tomllib` (so Python 3.11+), and Resend is called with `urllib.request`. Don't add `requests`, `httpx` or `python-dotenv` for this.

**Paths follow XDG** and never point inside the checkout: config in `$XDG_CONFIG_HOME/profile-availability`, status and error logs in `$XDG_DATA_HOME/profile-availability`, screenshots, debug HTML, the errors already emailed and the persistent Chrome profile in `$XDG_STATE_HOME/profile-availability`. Chrome runs with `user_data_dir` pointed at the profile dir, so one trusted browser identity with its cookies and any bot-management clearance survives between rounds instead of starting blank each time. The service also runs from that state directory, because SeleniumBase writes `downloaded_files/` into the working directory. The systemd user manager sets no XDG variables, so the Makefile writes the installing shell's three XDG directories into the unit. It fills in the working directory the same way rather than using `StateDirectory=` or `%S`, which mean `~/.config` in user units on older systemd such as Debian 12's 252. Output goes to the journal (`make logs`).

**The status log is the state.** `<profile>.txt` only gets a line when the status changes, and its last line is the previous status. A line is `date time status`, followed by the location when one was found; the location may contain spaces, so parse the status as the third whitespace-separated field. Read the previous status before `write_status`, since that call makes the new one the last line. A missing file means an unknown previous status, which counts as a change: it goes into the digest as a first check, and a screenshot is taken when the first status is `online`.

**Failures are per profile.** Any exception during a check writes the page source to the debug directory and a line to `<profile>.errors.txt`, then the loop moves on. When Chrome shows its own error page instead of the site (`document.URL` starts with `chrome-error://`), `check_status` raises `PageLoadError` with Chrome's error code before waiting for any selector, and no page source is saved. A failed check produces no change for the digest, but a `Failure` for the error email. A mail failure is printed and swallowed, so it never turns into a check failure.

**Errors are emailed when they are new.** `notify_failures` compares the round's failures with `reported-errors.json`, which maps each source (a profile, `checker` or `email`) to its last emailed error, mails the ones that differ, then replaces the file with the round's failures. When the mail fails, the errors it held are left out of the file, so the next round retries them. It is on disk because an exception outside the per-profile checks, such as Chrome not starting, is mailed by `main` and raised again: the process exits, and systemd kills any leftover Chrome and restarts the service every few seconds. Without the file, each restart would send the same email.

**SIGTERM cancels the main task**, and the `finally` in `run_checks` then closes Chrome. Catch `Exception`, never `BaseException` or `asyncio.CancelledError`, inside a round, or stopping the service leaves Chrome running. The unit uses `KillMode=mixed` so systemd sends SIGTERM to the checker alone and lets it close Chrome.

**Resend requires a `User-Agent` header** and rejects requests without one with a 403, so keep the header in `send_mail`.

## Don't commit

`config.toml` (it holds the Resend API key and the watched URLs), `.venv/`, status logs, screenshots or debug HTML. Commit directly on `master`.
