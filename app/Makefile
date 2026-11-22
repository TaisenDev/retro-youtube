TARGET := iphone:clang:16.5:8.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = RetroYT
RetroYT_FILES = \
	Source/App/main.m \
	Source/App/RYTAppDelegate.m \
	Source/App/RYTRootViewController.m \
	Source/Domain/RYTVideo.m \
	Source/Domain/RYTVideoFormat.m \
	Source/Data/RYTAPI.m \
	Source/Data/RYTLibraryStore.m \
	Source/Data/RYTLocalTV.m \
	Source/Data/YouTube/RYTInnerTubeClient.m \
	Source/Data/YouTube/RYTYouTubeAuth.m \
	Source/Data/YouTube/RYTYouTubeData.m \
	Source/Design/RYTTheme.m \
	Source/Design/RYTIcons.m \
	Source/Design/RYTThumbnailView.m \
	Source/Features/Discovery/RYTDiscoveryViewController.m \
	Source/Features/Discovery/RYTSearchHistoryViewController.m \
	Source/Features/Discovery/RYTVideoTile.m \
	Source/Features/Library/RYTSavedVideoCell.m \
	Source/Features/Library/RYTSavedVideosViewController.m \
	Source/Features/Playback/RYTPlaybackCells.m \
	Source/Features/Playback/RYTDescriptionViewController.m \
	Source/Features/Playback/RYTCommentsViewController.m \
	Source/Features/Playback/RYTTVPickerViewController.m \
	Source/Features/Playback/RYTPlayerViewController.m \
	Source/Features/Settings/RYTSettingsViewController.m \
	Source/Features/Settings/RYTYouTubeAccountViewController.m

RetroYT_FRAMEWORKS = UIKit Foundation AVFoundation AVKit MediaPlayer Security ImageIO
RetroYT_CFLAGS = -fobjc-arc -Wno-deprecated-declarations \
	-ISource/App -ISource/Domain -ISource/Data -ISource/Data/YouTube -ISource/Design \
	-ISource/Features/Discovery -ISource/Features/Library -ISource/Features/Playback -ISource/Features/Settings

include $(THEOS_MAKE_PATH)/application.mk
