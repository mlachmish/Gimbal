.PHONY: all app plugin profile test live
all: app plugin profile
app:
	./Scripts/build.sh
plugin: app
	./Scripts/plugin.sh
profile:
	mkdir -p outputs
	python3 Scripts/profile.py
test:
	./Scripts/test.sh
live:
	./Scripts/live.sh
