TARGET := iphone:clang:latest:14.0
# ponytail: arm64 only; SpecFakeJailbreak.s is plain arm64 and Spectrum TV is an arm64 App Store app
ARCHS = arm64
THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OffTheSpectrum

OffTheSpectrum_FILES = SpecNetworkCompat.m SpecFakeJailbreak.s fishhook.c
OffTheSpectrum_CFLAGS = -O2 -Wall
OffTheSpectrum_FRAMEWORKS = CoreFoundation CFNetwork Foundation

include $(THEOS_MAKE_PATH)/tweak.mk
