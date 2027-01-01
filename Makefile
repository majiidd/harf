.PHONY: setup app run test zip install clean

setup:            ## Build tinyasr and download the bundled models
	scripts/setup.sh

app:              ## Build build/Harf.app
	scripts/build-app.sh release

run: app          ## Build and open the app
	open build/Harf.app

test:             ## Run the tests
	scripts/test.sh

zip: app          ## Package the app for a release
	ditto -c -k --keepParent build/Harf.app build/Harf.zip

install: app      ## Copy the app to /Applications
	ditto build/Harf.app /Applications/Harf.app

clean:
	rm -rf build .build
