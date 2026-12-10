# Peep Show build, sign and install. Run on the Mac that will run Peep Show (the signing identity
# lives in that Mac's login keychain). Signed the same way every time, so the Accessibility grant
# (keyed to the "Peep Show Local Signing" certificate) survives rebuilds.
#
#   make cert      once per Mac: create the "Peep Show Local Signing" identity (may ask for your password)
#   make install   build, sign, install to ~/Applications and relaunch
#   make test      run the unit tests
#   make dump      print live camera / mic / screen / private-window state (ARGS=--watch)
#   make probe     run the original prototype probe once (make watch: every second)

APP_NAME    := PeepShow
IDENTITY    ?= Peep Show Local Signing
INSTALL_DIR ?= $(HOME)/Applications
APP         := build/Peep Show.app
BIN         := .build/release

.PHONY: help test build app cert sign install dump clean probe watch snapshots test-warning icon

help:
	@sed -n '1,10p' Makefile | sed 's/^# \{0,1\}//'

test:
	swift test

build:
	swift build -c release --product $(APP_NAME)
	swift build -c release --product peepshow-dump

app: build
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS"
	cp $(BIN)/$(APP_NAME) "$(APP)/Contents/MacOS/$(APP_NAME)"
	cp Resources/Info.plist "$(APP)/Contents/Info.plist"
	mkdir -p "$(APP)/Contents/Resources"
	cp Resources/AppIcon.icns "$(APP)/Contents/Resources/AppIcon.icns"

cert:
	scripts/make-signing-cert.sh "$(IDENTITY)"

sign: app
	@security find-identity -v -p codesigning | grep -qF '"$(IDENTITY)"' || \
		{ echo "No \"$(IDENTITY)\" signing identity on this Mac. Run: make cert"; exit 1; }
	codesign --force --sign "$(IDENTITY)" "$(APP)"
	codesign --verify --strict "$(APP)"
	@codesign -d -r- "$(APP)" 2>&1 | grep designated

install: sign
	@pkill -x $(APP_NAME) && sleep 1 || true
	mkdir -p $(INSTALL_DIR)
	rm -rf "$(INSTALL_DIR)/Peep Show.app"
	ditto "$(APP)" "$(INSTALL_DIR)/Peep Show.app"
	open "$(INSTALL_DIR)/Peep Show.app"
	@echo "Installed $(INSTALL_DIR)/Peep Show.app"

dump: build
	$(BIN)/peepshow-dump $(ARGS)

clean:
	rm -rf build .build

build/probe: probe/probe.swift
	mkdir -p build && swiftc -O probe/probe.swift -o build/probe

probe: build/probe
	build/probe

watch: build/probe
	build/probe --watch

# Render every Settings pane in light and dark mode to build/snapshots.
snapshots:
	swift build --product $(APP_NAME)
	rm -rf build/snapshots
	PEEPSHOW_SNAPSHOT_DIR=$(CURDIR)/build/snapshots .build/debug/$(APP_NAME)

# Show the installed app's test banner for 5 s (LEVEL=gentle for the gentle one).
test-warning:
	swift -e 'import Foundation; DistributedNotificationCenter.default().postNotificationName(.init("com.jedwards.peepshow.test"), object: "$(or $(LEVEL),full)", userInfo: nil, deliverImmediately: true)'

# Redraw the app icon into Resources/AppIcon.icns.
icon:
	mkdir -p build && swiftc -O scripts/icon/main.swift scripts/icon/Concepts.swift Sources/PeepShow/Art/IconArt.swift -o build/make-icon && build/make-icon Resources/AppIcon.icns
