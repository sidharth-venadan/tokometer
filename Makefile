APP_NAME    := Tokometer
APP_BUNDLE  := build/$(APP_NAME).app
INSTALL_DIR := /Applications
INSTALLED    = $(INSTALL_DIR)/$(APP_NAME).app
# Only `uninstall` needs this, so it's looked up when used.
BUNDLE_ID    = $(shell /usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" Support/Info.plist)
VERSION      = $(shell /usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Support/Info.plist)
DMG          = build/$(APP_NAME)-$(VERSION).dmg
DMG_STAGING := build/dmg

CLT_DIR     := /Library/Developer/CommandLineTools

# Quits the running app, forcing it if it hasn't quit after 5 seconds.
QUIT = pkill -x "$(APP_NAME)"; \
	for _ in $$(seq 25); do pgrep -x "$(APP_NAME)" >/dev/null || exit 0; sleep 0.2; done; \
	pkill -9 -x "$(APP_NAME)"; true

# Use the Command Line Tools if the selected Xcode toolchain can't run Swift.
ifneq ($(shell swift --version >/dev/null 2>&1 && echo ok),ok)
export DEVELOPER_DIR := $(CLT_DIR)
endif

# The Command Line Tools ship Swift Testing outside the default search path.
ifeq ($(DEVELOPER_DIR),$(CLT_DIR))
TEST_FLAGS := -Xswiftc -F$(CLT_DIR)/Library/Developer/Frameworks \
              -Xlinker -rpath -Xlinker $(CLT_DIR)/Library/Developer/Frameworks \
              -Xlinker -rpath -Xlinker $(CLT_DIR)/Library/Developer/usr/lib
endif

.PHONY: all app dmg run install uninstall test format lint clean

all: app

app:
	swift build -c release --product $(APP_NAME)
	rm -rf "$(APP_BUNDLE)"
	mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	cp "$$(swift build -c release --show-bin-path)/$(APP_NAME)" "$(APP_BUNDLE)/Contents/MacOS/"
	mkdir -p "$(APP_BUNDLE)/Contents/Resources"
	cp Support/Info.plist "$(APP_BUNDLE)/Contents/"
	cp Support/AppIcon.icns "$(APP_BUNDLE)/Contents/Resources/"
	codesign --force --options runtime --entitlements Support/$(APP_NAME).entitlements \
		--sign - "$(APP_BUNDLE)"

dmg: app
	rm -rf "$(DMG_STAGING)" "$(DMG)"
	mkdir -p "$(DMG_STAGING)"
	cp -R "$(APP_BUNDLE)" "$(DMG_STAGING)/"
	ln -s /Applications "$(DMG_STAGING)/Applications"
	hdiutil create -volname "$(APP_NAME)" -srcfolder "$(DMG_STAGING)" -format UDZO -ov "$(DMG)"
	rm -rf "$(DMG_STAGING)"

run: app
	open "$(APP_BUNDLE)"

install: app
	@$(QUIT)
	rm -rf "$(INSTALLED)"
	cp -R "$(APP_BUNDLE)" "$(INSTALL_DIR)/"
	open "$(INSTALLED)"

uninstall:
	@$(QUIT)
	rm -rf "$(INSTALLED)"
	-defaults delete "$(BUNDLE_ID)" 2>/dev/null
	@echo "To also remove its sandbox data, delete ~/Library/Containers/$(BUNDLE_ID)"

test:
	swift test $(TEST_FLAGS)

format:
	swift format --in-place --recursive Package.swift Sources Tests

lint:
	swift format lint --strict --recursive Package.swift Sources Tests

clean:
	rm -rf .build build
