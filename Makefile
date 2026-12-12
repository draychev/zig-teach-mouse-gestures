.PHONY: build clean run test

ZIG ?= zig
TARGET ?= x86_64-windows-gnu

ifeq ($(OS),Windows_NT)
SHELL := cmd.exe
.SHELLFLAGS := /D /C
ifneq ($(filter ARM64 arm64,$(PROCESSOR_ARCHITECTURE) $(PROCESSOR_ARCHITEW6432)),)
TARGET := aarch64-windows-gnu
endif
endif

BUILD_CMD = $(ZIG) build -Dtarget=$(TARGET) -Doptimize=ReleaseSmall

build:
	$(BUILD_CMD)

clean:
ifeq ($(OS),Windows_NT)
	if exist zig-out rmdir /S /Q zig-out
	if exist .zig-cache rmdir /S /Q .zig-cache
else
	rm -rf zig-out .zig-cache
endif

run: clean
	$(BUILD_CMD)
ifeq ($(OS),Windows_NT)
	zig-out\bin\MouseAtlas.exe
else
	$(if $(WINE),$(WINE),wine) zig-out/bin/MouseAtlas.exe
endif

test:
	$(ZIG) build test
