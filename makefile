#######################################################################
# Package-Custom Variables
PACKAGE=dust_filter
SDIST_DEPS = $(PACKAGE)/*.py $(addprefix $(PACKAGE)/, DATE VERSION) \
	makefile setup.py MANIFEST.in
CLEAN_FILES = log
###################################################################
SHELL := /bin/bash

# Standard Makefile Variables

# Version Management
DATEFILE := $(PACKAGE)/DATE
VERSIONFILE := $(PACKAGE)/VERSION
export GIT_BRANCH := $(shell git rev-parse --abbrev-ref HEAD 2>/dev/null)
GIT_VERSION := $(shell git describe --tags --dirty --always \
	--match 'v*.*.*' 2>/dev/null)
BASE_DATE := $(shell cat $(DATEFILE))
#BASE_VERSION := $(shell cat $(VERSIONFILE) | sed -e s/-.*//g)
BASE_VERSION := $(shell cat $(VERSIONFILE))
TODAY := $(shell date +%Y/%m/%d)
export VERSION := $(if $(GIT_VERSION),$(GIT_VERSION),$(BASE_VERSION))
#export VERSION = $(BASE_VERSION)
DATE := $(if $(GIT_VERSION), $(TODAY), $(BASE_DATE))
#DATE = $(BASE_DATE)
export UVERSION := $(shell echo $(VERSION) | sed -e s/\\./_/g)
BUMPVERSION := bumpversion --config-file=.bumpversion.$(GIT_BRANCH)

###############################################################################
# Standard Build Targets

# distribution
dist: FORCE sdist rpm archive

# export an archive of the current git working directory (if we are in one)
archive:
	@ARCHCMD="git archive --prefix=$(DIMAGE)_archive-$(VERSION)/ \
		-o dist/$(DIMAGE)_archive-$(VERSION).tar.gz \
		$(GIT_BRANCH)"; \
	if [ -d .git ]; then \
		mkdir -p dist; \
		echo $$ARCHCMD; $$ARCHCMD; \
	else \
		echo "skipping archive creation - this IS an archive"; \
	fi

sdist: .sdist.build FORCE
.sdist.build: $(SDIST_DEPS)
	echo $(VERSION) > $(VERSIONFILE)
	echo $(DATE) > $(DATEFILE)
	python setup.py --version=$(VERSION) sdist
	touch .sdist.build

rpm: .rpm.build FORCE
.rpm.build: $(SDIST_DEPS) setup.cfg
	echo $(VERSION) > $(VERSIONFILE)
	echo $(DATE) > $(DATEFILE)
	python setup.py --version=$(VERSION) bdist_rpm
	touch .rpm.build

deb: deb-source FORCE
	@echo "========================================"
	@echo "Debian source package created in dist/"
	@echo "To build on Raspberry Pi:"
	@echo "  1. Copy dist/DF2000-$(VERSION).tar.gz to RPi"
	@echo "  2. Extract: tar xzf DF2000-$(VERSION).tar.gz"
	@echo "  3. cd DF2000-$(VERSION)"
	@echo "  4. Build: dpkg-buildpackage -us -uc"
	@echo "  5. Install: sudo dpkg -i ../df2000_*.deb"
	@echo "========================================"

deb-source: .deb-source.build FORCE
.deb-source.build: $(SDIST_DEPS) debian/control debian/rules
	echo $(VERSION) > $(VERSIONFILE)
	echo $(DATE) > $(DATEFILE)
	mkdir -p dist
	mkdir -p build/DF2000-$(VERSION)
	cp -r $(PACKAGE) debian config docs setup.py makefile MANIFEST.in \
		df2000 plotdust README.md build/DF2000-$(VERSION)/
	cd build && tar czf ../dist/DF2000-$(VERSION).tar.gz \
		--exclude='.git' \
		--exclude='*.pyc' \
		--exclude='__pycache__' \
		--exclude='.*.build' \
		DF2000-$(VERSION)
	/bin/rm -rf build/DF2000-$(VERSION)
	touch .deb-source.build

 clean:
	/bin/rm -rf sdist dist build .*.build
	$(MAKE) -C docs clean

########################################################################
# Remote build target

# The target comes from PI_HOST in the local deploy config (not in git;
# template: deploy/deploy.conf.example), or `make rbuild RPi_HOST=...`.
DEPLOY_CONF ?= $(HOME)/.config/dust-filter/deploy.conf
-include $(DEPLOY_CONF)
PI_HOST ?= pi@dust-filter.local
RPi_HOST ?= $(PI_HOST)

rbuild: deb-source
	@echo "Building .deb on $(RPi_HOST)..."
	scp dist/DF2000-$(VERSION).tar.gz $(RPi_HOST):~
	ssh $(RPi_HOST) '\
		cd ~ && \
		rm -rf DF2000-$(VERSION) && \
		tar xzf DF2000-$(VERSION).tar.gz && \
		cd DF2000-$(VERSION) && \
		dpkg-buildpackage -us -uc'
	@echo "Build complete. .deb is at $(RPi_HOST):~/df2000_*.deb"

########################################################################
# development, release, and convenience targets

FORCE:

info:
	@echo "GIT_BRANCH   = $(GIT_BRANCH)"
	@echo "BASE_VERSION = $(BASE_VERSION)"
	@echo "GIT_VERSION  = $(GIT_VERSION)"
	@echo "VERSION      = $(VERSION)"
	@echo "UVERSION     = $(UVERSION)"

release patch minor major: ensure_release_branch
	@BVOUT=`$(BUMPVERSION) --allow-dirty --dry-run --list $@`; \
	NV=`echo $$BVOUT | grep new_version | sed -r s,"^.*=",,`; \
	PROMPT="release version $$NV from branch $(GIT_BRANCH)? [y/n] "; \
	read -p "$$PROMPT" -n 1 -r; echo; \
	if [[ ! $$REPLY =~ ^[Yy]$$ ]]; then \
	  echo "aborting on user command"; exit 1; fi

	@echo "proceeding with release"
	$(BUMPVERSION) $@
	echo v`cat .baseversion.$(GIT_BRANCH)` > $(VERSIONFILE)
	echo $(TODAY) > $(DATEFILE)
	git add -u
	git commit -m "releasing version `cat .baseversion.$(GIT_BRANCH)`"
	git tag v`cat .baseversion.$(GIT_BRANCH)`

ensure_release_branch:
	@if [[ -z "$(GIT_BRANCH)" ]]; \
	    then echo "ERROR: not in a working tree"; exit 1; fi
	@if [[ ! "$(GIT_BRANCH)" =~ ^(master|unstable)$$ ]]; \
	    then echo "ERROR: $(GIT_BRANCH) is not releasable branch"; \
	    exit 1; fi

############################################################################
# Custom Targets

test: privacy-check
	mkdir -p log
	python3 -m dust_filter.core -M


# Fails if a personal-data marker (list kept outside the repo) is in the
# tree. tools/privacy-check --help for the hook modes.
privacy-check:
	tools/privacy-check --tree

install-hooks:
	tools/privacy-check --install-hooks
