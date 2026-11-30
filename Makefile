THEOS ?= $(HOME)/theos
ARCHS ?= arm64
TARGET = iphone:clang:16.5:15.0
INSTALL_TARGET_PROCESSES = SpringBoard
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NotificationPlatterGlass
NotificationPlatterGlass_FILES = Tweak.xm NPGGlassPlatterView.m
NotificationPlatterGlass_CFLAGS = -fobjc-arc -Wall -Wextra -Werror
NotificationPlatterGlass_FRAMEWORKS = UIKit QuartzCore Accelerate
NotificationPlatterGlass_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk
