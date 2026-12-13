.PHONY: install install-service uninstall-service start stop restart status logs

SERVICE := profile-availability
CONFIG_HOME := $(or $(XDG_CONFIG_HOME),$(HOME)/.config)
DATA_HOME := $(or $(XDG_DATA_HOME),$(HOME)/.local/share)
STATE_HOME := $(or $(XDG_STATE_HOME),$(HOME)/.local/state)
UNIT_DIR := $(CONFIG_HOME)/systemd/user
STATE_DIR := $(STATE_HOME)/$(SERVICE)
PYTHON ?= $(shell python3 -c 'import os, sys; print(os.path.realpath(sys.executable))' 2>/dev/null)

install:
	$(if $(PYTHON),,$(error python3 not found: put it on PATH, or pass PYTHON=/path/to/python3))
	$(PYTHON) -m venv --clear .venv
	.venv/bin/pip install --quiet --upgrade pip
	.venv/bin/pip install --quiet -r requirements.txt

install-service: install
	mkdir -p $(UNIT_DIR) $(STATE_DIR)
	sed -e 's|@CHECKOUT@|$(CURDIR)|g' -e 's|@STATE_DIR@|$(STATE_DIR)|g' \
		-e 's|@CONFIG_HOME@|$(CONFIG_HOME)|g' -e 's|@DATA_HOME@|$(DATA_HOME)|g' -e 's|@STATE_HOME@|$(STATE_HOME)|g' \
		deploy/$(SERVICE).service > $(UNIT_DIR)/$(SERVICE).service
	systemctl --user daemon-reload
	systemctl --user enable $(SERVICE)
	systemctl --user restart $(SERVICE)
	loginctl enable-linger

uninstall-service:
	systemctl --user disable --now $(SERVICE)
	rm -f $(UNIT_DIR)/$(SERVICE).service
	systemctl --user daemon-reload

start stop restart:
	systemctl --user $@ $(SERVICE)

status:
	-systemctl --user status $(SERVICE)

logs:
	journalctl --user -u $(SERVICE) -f
