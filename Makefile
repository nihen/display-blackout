.DELETE_ON_ERROR:
APP = build/DisplayBlackout.app
STRINGS = $(wildcard Resources/*.lproj/Localizable.strings)
LANGUAGES = $(patsubst Resources/%.lproj/Localizable.strings,%,$(STRINGS))
SYNC = rsync -rc --delete --include='/*.lproj/' --include='/*.lproj/Localizable.strings' --exclude='*'
CHECK = build/Check.app/Contents
BIN = $(APP)/Contents/MacOS/DisplayBlackout
export MACOSX_DEPLOYMENT_TARGET = 13.0

.PHONY: build run test
build: $(BIN)
	plutil -lint $(STRINGS)
	$(SYNC) Resources/ $(APP)/Contents/Resources/
	cp Info.plist $(APP)/Contents/
	codesign --force --sign - $(APP)

$(BIN): main.swift Makefile
	mkdir -p $(APP)/Contents/MacOS
	xcrun swiftc -swift-version 6 -O main.swift -o $(BIN)

run: build
	open $(APP)

test: build
	codesign --verify --strict $(APP)
	mkdir -p $(CHECK)/MacOS
	cp $(APP)/Contents/Info.plist $(CHECK)/
	plutil -replace CFBundleIdentifier -string io.github.nihen.DisplayBlackout.Tests $(CHECK)/Info.plist
	$(SYNC) $(APP)/Contents/Resources/ $(CHECK)/Resources/
	xcrun swiftc -swift-version 6 -D TEST main.swift -o $(CHECK)/MacOS/DisplayBlackout
	@set -e; for lang in $(LANGUAGES); do \
		EXPECTED_LANGUAGE=$$lang $(CHECK)/MacOS/DisplayBlackout -AppleLanguages "($$lang)"; \
	done
	EXPECTED_LANGUAGE=en $(CHECK)/MacOS/DisplayBlackout -AppleLanguages '(zxx)'
