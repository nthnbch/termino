.PHONY: all app saver run install install-saver screenshot clean
all:
	./scripts/build.sh all
app:
	./scripts/build.sh app
saver:
	./scripts/build.sh saver
run: app
	open build/Termino.app
install: app
	rm -rf /Applications/Termino.app && cp -R build/Termino.app /Applications/
install-saver: saver
	mkdir -p ~/Library/Screen\ Savers && rm -rf ~/Library/Screen\ Savers/Termino.saver && cp -R build/Termino.saver ~/Library/Screen\ Savers/
screenshot: app
	build/Termino.app/Contents/MacOS/Termino --snapshot docs/screenshot.png 6 1600 900
clean:
	rm -rf build
