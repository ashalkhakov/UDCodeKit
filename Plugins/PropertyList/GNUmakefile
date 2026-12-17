#
# PropertyList.bundle on GNUstep: a property list's own editor (see
# Sources/UDPlistPlugin.h), in UDCode.app's PlugIns. Its references to
# UDCodeKit and UDPieceTable are left for the application to resolve when it
# loads the bundle (on Windows a DLL is linked against them: UD_PLUGIN_LIBS).
#
BUNDLE_NAME = PropertyList
BUNDLE_EXTENSION = .bundle

include ../../scripts/gnustep.make
include $(GNUSTEP_MAKEFILES)/common.make

PropertyList_OBJC_FILES = $(wildcard Sources/*.m)
PropertyList_PRINCIPAL_CLASS = UDPlistPlugin
PropertyList_NEEDS_GUI = yes
PropertyList_RESOURCE_FILES = Resources/LanguageInfo.plist $(wildcard Resources/*.xib)
PropertyList_INCLUDE_DIRS = -I$(UD_INCLUDE) -I$(UD_INCLUDE)/UDCodeKit -ISources
PropertyList_STANDARD_INSTALL = no
PropertyList_BUNDLE_LIBS += $(UD_PLUGIN_LIBS)

include $(GNUSTEP_MAKEFILES)/bundle.make
