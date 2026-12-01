.PHONY: test deb lint
test:
	sh tests/test_engine.sh
	sh tests/test_cli.sh
	sh tests/test_env_menu.sh
deb:
	sh build-deb.sh
lint:
	shellcheck -s sh usr/lib/pardus-recovery/*.sh usr/bin/pardus-recovery etc/grub.d/40_pardus_recovery
	python3 -m py_compile usr/bin/pardus-recovery-gui
