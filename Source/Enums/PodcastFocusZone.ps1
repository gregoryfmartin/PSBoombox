using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# PODCAST FOCUS ZONE
#
# IDENTIFIES WHICH PRIMARY PANEL HAS KEYBOARD FOCUS IN PODCAST MODE.
#
###############################################################################

Enum PodcastFocusZone {
    Subscriptions
    Episodes
    PlaybackControls
}
