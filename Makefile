# the Phigros++ installer for rootless jailbreaks, built with the tools of shell.nix (direnv): the app that copies the
# game as Phigros++, and the tweak that loads Phigros++ in that copy. it carries the latest release for when github
# can't be reached

VERSION := $(shell sed -n 's/^Version: //p' package/control)
# where the APT repo is served, and who signs it with their own gpg: package/phigrospp.gpg is that key's public half
REPO := https://apt.phigros.tools
KEY := B55F7EF14FA38595885560B84077A1913E850074
DEB := out/phigrospp-installer.deb
ROOT := build/deb/var/jb
APP := $(ROOT)/Applications/Phigros++ Installer.app
TWEAK := $(ROOT)/usr/lib/TweakInject/PhigrosPlusPlus
DOC := $(ROOT)/usr/share/doc/sh.molly.phigrosplusplus.installer
CC := clang -target arm64-apple-ios15.0 -isysroot $(IOS_SDK) -fuse-ld=lld -Os -Wall -Wextra -Wl,-dead_strip -Wl,-x
FRAMEWORKS := $(addprefix -framework ,UIKit QuartzCore CoreGraphics CoreText Foundation)
SOURCES := $(filter-out src/tweak.m,$(wildcard src/*.m))
# where make install puts it, over ssh: mobile@<address>
DEVICE ?=
# dates every file of the package the same, so the same sources and release give the same package
export SOURCE_DATE_EPOCH := 1577836800

.PHONY: all repo install clean
.DELETE_ON_ERROR:

all: $(DEB)

build/release/phigrospp.ios build/release/phigrospp.version &:
	scripts/fetch.sh build/release

$(DEB): Makefile $(wildcard src/* package/* LICENSES/*) LICENSE release.pub fonts/Saira.ttf \
		build/release/phigrospp.ios build/release/phigrospp.version
	rm -rf build/deb && mkdir -p build/deb/DEBIAN "$(APP)" $(dir $(TWEAK)) $(DOC) out
	$(CC) -fobjc-arc $(FRAMEWORKS) -o "$(APP)/installer" $(SOURCES)
	ldid -Spackage/entitlements.plist "$(APP)/installer"
	sed 's/@VERSION@/$(VERSION)/' package/Info.plist > "$(APP)/Info.plist"
	for icon in 60x60@2x:120 60x60@3x:180 76x76@2x~ipad:152 83.5x83.5@2x~ipad:167; do \
		rsvg-convert -w $${icon#*:} -o "$(APP)/Icon$${icon%:*}.png" package/icon.svg; done
	cp release.pub fonts/Saira.ttf package/copy.plist build/release/phigrospp.ios build/release/phigrospp.version "$(APP)"
	$(CC) -fobjc-arc -dynamiclib -framework Foundation -o $(TWEAK).dylib src/tweak.m
	ldid -S $(TWEAK).dylib
	cp package/filter.plist $(TWEAK).plist
	cp LICENSE LICENSES/* $(DOC)
	mkdir -p $(ROOT)/etc/apt/trusted.gpg.d && cp package/phigrospp.gpg $(ROOT)/etc/apt/trusted.gpg.d
	sed 's|@REPO@|$(REPO)|' package/control > build/deb/DEBIAN/control
	install -m 755 package/postinst package/prerm build/deb/DEBIAN
	chmod -R u=rwX,go=rX build/deb
	dpkg-deb --root-owner-group -Zxz -b build/deb $@

# the APT repo as static files to serve at $(REPO): Sileo first asks for Packages.zst, Zebra for Packages.bz2
repo: $(DEB)
	rm -rf out/repo && mkdir -p out/repo/debs
	cp $(DEB) out/repo/debs/phigrospp-installer_$(VERSION).deb
	sed 's|@REPO@|$(REPO)|g' repo/index.html > out/repo/index.html
	cp repo/sileo.json fonts/Saira.ttf LICENSES/Saira-OFL.txt out/repo
	rsvg-convert -w 180 -o out/repo/CydiaIcon.png package/icon.svg
	cd out/repo && dpkg-scanpackages -m debs > Packages && bzip2 -k Packages && zstd -q Packages && \
		sums=$$(sha256sum Packages*) && \
		{ cat ../../repo/Release; echo "Date: $$(date -Ru)"; echo SHA256:; echo "$$sums" | while read -r hash name; do \
		echo " $$hash $$(stat -c %s $$name) $$name"; done; } > Release
	gpg --batch --yes --local-user $(KEY) --armor --detach-sign --output out/repo/Release.gpg out/repo/Release

install: $(DEB)
	scp $(DEB) $(DEVICE):/var/jb/tmp/phigrospp-installer.deb
	ssh -t $(DEVICE) /var/jb/usr/bin/sudo /var/jb/usr/bin/apt-get install -y /var/jb/tmp/phigrospp-installer.deb

clean:
	rm -rf build out
