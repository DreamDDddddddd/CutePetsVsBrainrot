.PHONY: build test

ROJO ?= rojo
LUAU ?= luau

build:
	mkdir -p build
	$(ROJO) build default.project.json -o build/CutePetsVsBrainrot.rbxlx

test:
	$(LUAU) tests/mvp_slice.luau
