.PHONY: build test run dev clean

dev:
	swift run

build:
	swift build -c release
	./scripts/build-app.sh

test:
	swift test

run: build
	open .build/release/CutPic.app

clean:
	swift package clean
	rm -rf .build
