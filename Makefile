.PHONY: check shellcheck test

SHELLCHECK_SOURCES := \
	omarchy-plugins \
	lib/validate-plugin.sh \
	plugins/bar-label/install.sh \
	plugins/bar-label/uninstall.sh \
	templates/shell-plugin/install.sh \
	templates/shell-plugin/uninstall.sh \
	plugins/update-health/bin/update-health \
	plugins/update-health/install.sh \
	plugins/update-health/uninstall.sh \
	plugins/update-health/hooks/post-update/zrenner-update-health

check: shellcheck test

shellcheck:
	shellcheck -x -P SCRIPTDIR $(SHELLCHECK_SOURCES)

test:
	bats tests
