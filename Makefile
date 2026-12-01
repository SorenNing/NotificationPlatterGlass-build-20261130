THEOS ?= $(HOME)/theos
ARCHS ?= arm64e
TARGET = iphone:clang:16.5:15.0
THEOS_LAYOUT_DIR = layout
INSTALL_TARGET_PROCESSES = SpringBoard
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NotificationPlatterGlass
NotificationPlatterGlass_FILES = Tweak.xm NPGGlassPlatterView.m NPGActionGlass.m
NotificationPlatterGlass_CFLAGS = -fobjc-arc -Wall -Wextra -Werror
NotificationPlatterGlass_FRAMEWORKS = UIKit QuartzCore CoreFoundation
NotificationPlatterGlass_LIBRARIES = substrate

BUNDLE_NAME = NotificationPlatterGlassPrefs
NotificationPlatterGlassPrefs_FILES = Prefs/NPGRootListController.m
NotificationPlatterGlassPrefs_CFLAGS = -fobjc-arc -I$(THEOS_PROJECT_DIR)/Prefs -Wall -Wextra -Werror
NotificationPlatterGlassPrefs_FRAMEWORKS = UIKit CoreFoundation
NotificationPlatterGlassPrefs_PRIVATE_FRAMEWORKS = Preferences
NotificationPlatterGlassPrefs_INSTALL_PATH = /Library/PreferenceBundles
NotificationPlatterGlassPrefs_RESOURCE_FILES = Prefs/Info.plist Prefs/Root.plist

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/bundle.mk
