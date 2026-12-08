.PHONY: check shellcheck test

SHELLCHECK_SOURCES := \
	omarchy-plugins \
	lib/validate-plugin.sh \
	plugins/bar-label/install.sh \
	plugins/bar-label/uninstall.sh \
	templates/shell-plugin/install.sh \
	templates/shell-plugin/uninstall.sh

check: shellcheck test

shellcheck:
	shellcheck -x $(SHELLCHECK_SOURCES)

test:
	bats tests
