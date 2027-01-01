.PHONY: setup cert app run test zip install clean

chip := $(if $(filter arm64,$(shell uname -m)),apple-silicon,intel)

setup:            ## Build tinyasr and download the bundled models
	scripts/setup.sh

cert:             ## Create a local code-signing cert so macOS keeps permissions across rebuilds
	scripts/setup-cert.sh

app:              ## Build build/Harf.app
	scripts/build-app.sh release

run: app          ## Build and open the app
	open build/Harf.app

test:             ## Run the tests
	scripts/test.sh

zip: app          ## Package the app for a release, for this Mac's chip
	ditto -c -k --keepParent build/Harf.app build/Harf-$(chip).zip

install: app      ## Copy the app to /Applications
	rm -rf /Applications/Harf.app && ditto build/Harf.app /Applications/Harf.app

clean:
	rm -rf build .build
