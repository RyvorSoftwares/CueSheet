ARCHS = armv7
TARGET = iphone:clang:9.3:9.0
THEOS_PACKAGE_SCHEME =
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = CueSheet
CueSheet_FILES = main.m
CueSheet_FRAMEWORKS = UIKit Foundation QuartzCore AVFoundation
CueSheet_CFLAGS = -fobjc-arc -marm -fno-optimize-sibling-calls
CueSheet_LDFLAGS = -lc++
CueSheet_INSTALL_PATH = /Applications
include $(THEOS_MAKE_PATH)/application.mk
